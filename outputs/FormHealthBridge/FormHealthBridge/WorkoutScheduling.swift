import SwiftUI
import WorkoutKit
import HealthKit
import CryptoKit

struct FormPlan: Codable {
 let schemaVersion:Int;let id:String;let name:String;let type:String;let notes:String;let segments:[Segment];let watchMode:String?
 struct Goal:Codable{let kind:String;let value:Double?}
 struct Target:Codable{let kind:String;let value:Double?}
 struct Segment:Codable{let name:String;let phase:String;let `repeat`:Int;let reps:Int?;let goal:Goal;let target:Target;let instructions:String}
 func native() throws -> WorkoutPlan {
  guard schemaVersion==1,!segments.isEmpty,segments.count<=100 else{throw PlanError.message("Invalid workout definition")}
  if !["outdoor-run","treadmill-run"].contains(type) {
   guard watchMode=="session-only" else{throw PlanError.message("Basic activity tracking requires explicit review in Form")}
   let activity:HKWorkoutActivityType
   switch type {case "strength":activity = .traditionalStrengthTraining;case "crossfit":activity = .crossTraining;case "hyrox":activity = .mixedCardio;case "interval":activity = .highIntensityIntervalTraining;case "recovery":activity = .flexibility;default:throw PlanError.message("Unsupported activity")}
   guard SingleGoalWorkout.supportsActivity(activity),SingleGoalWorkout.supportsGoal(.open,activity:activity,location:.unknown) else{throw PlanError.message("Apple does not support scheduling this activity on this device. Keep the workout in Form.")}
   let workout=SingleGoalWorkout(activity:activity,goal:.open)
   return WorkoutPlan(.goal(workout),id:try stableID())
  }
  guard CustomWorkout.supportsActivity(.running) else{throw PlanError.message("Running compositions unsupported on this device")}
  let location:HKWorkoutSessionLocationType=type=="treadmill-run" ? .indoor:.outdoor
  func step(_ s:Segment)throws->WorkoutStep {
   guard s.repeat>0,s.repeat<=100,s.reps==nil else{throw PlanError.message("Exercise reps require Form guidance")}
   let goal:WorkoutGoal
   switch s.goal.kind {case "open":goal = .open;case "time":guard let v=s.goal.value,v.isFinite,v>0 else{throw PlanError.message("Invalid time")};goal = .time(v,.seconds);case "distance":guard let v=s.goal.value,v.isFinite,v>0 else{throw PlanError.message("Invalid distance")};goal = .distance(v,.meters);default:throw PlanError.message("Invalid goal")}
   guard CustomWorkout.supportsGoal(goal,activity:.running,location:location) else{throw PlanError.message("Goal unsupported by Apple Workout")}
   var alert:(any WorkoutAlert)?=nil
   if s.target.kind != "none" {
    guard let v=s.target.value,v.isFinite,v>0 else{throw PlanError.message("Invalid target")}
    let speed:Double
    switch s.target.kind {case "mph":speed=v*1609.344/3600;case "min-mile":speed=1609.344/(v*60);case "min-km":speed=1000/(v*60);default:throw PlanError.message("This target is not implemented natively; keep it in Form")}
    let speedAlert=SpeedThresholdAlert(target:Measurement(value:speed,unit:.metersPerSecond),metric:.current)
    guard CustomWorkout.supportsAlert(speedAlert,activity:.running,location:location) else{throw PlanError.message("Speed alert unsupported for this activity/location")};alert=speedAlert
   }
   if #available(iOS 18.0,*){return WorkoutStep(goal:goal,alert:alert,displayName:String((s.name+" · "+s.instructions).prefix(120)))}
   return WorkoutStep(goal:goal,alert:alert)
  }
  var warmup:WorkoutStep?,cooldown:WorkoutStep?,blocks:[IntervalBlock]=[]
  for (i,s) in segments.enumerated(){let item=try step(s);switch s.phase{case "warmup":guard i==0,s.repeat==1 else{throw PlanError.message("Warm-up must be first and single")};warmup=item;case "cooldown":guard i==segments.count-1,s.repeat==1 else{throw PlanError.message("Cooldown must be last and single")};cooldown=item;case "work","recovery":blocks.append(IntervalBlock(steps:[IntervalStep(s.phase=="recovery" ? .recovery:.work,step:item)],iterations:s.repeat));default:throw PlanError.message("Invalid segment phase")}}
  guard !blocks.isEmpty else{throw PlanError.message("Add a work interval")}
  let workout=CustomWorkout(activity:.running,location:location,displayName:name,warmup:warmup,blocks:blocks,cooldown:cooldown)
  return WorkoutPlan(.custom(workout),id:try stableID())
 }
 private func stableID()throws->UUID {
  let encoder=JSONEncoder();encoder.outputFormatting=[.sortedKeys];let digest=SHA256.hash(data:try encoder.encode(self));let bytes=Array(digest.prefix(16));return UUID(uuid:(bytes[0],bytes[1],bytes[2],bytes[3],bytes[4],bytes[5],bytes[6],bytes[7],bytes[8],bytes[9],bytes[10],bytes[11],bytes[12],bytes[13],bytes[14],bytes[15]))
 }
}
enum PlanError:LocalizedError{case message(String);var errorDescription:String?{if case .message(let s)=self{return s};return nil}}
struct WatchPlanQueue:Decodable{let plans:[Item];let skipped:[Skipped];let later:Int;struct Item:Decodable{let date:String;let workout:FormPlan};struct Skipped:Decodable{let name:String;let date:String;let reason:String}}
@MainActor final class WatchPlanner:ObservableObject{
 @Published var status="Load plans to review the next 7 days. Nothing is sent until you authorize scheduling."
 @Published var queue:WatchPlanQueue?;@Published var busy=false
 @Published var results:[String]=[]
 private func report(){let value:[String:Any]=["status":status,"results":results,"checkedAt":Date().timeIntervalSince1970,"supportedActivities":["strength":SingleGoalWorkout.supportsActivity(.traditionalStrengthTraining),"crossfit":SingleGoalWorkout.supportsActivity(.crossTraining),"hyrox":SingleGoalWorkout.supportsActivity(.mixedCardio),"interval":SingleGoalWorkout.supportsActivity(.highIntensityIntervalTraining),"recovery":SingleGoalWorkout.supportsActivity(.flexibility)]];if let folder=FileManager.default.urls(for:.documentDirectory,in:.userDomainMask).first,let data=try? JSONSerialization.data(withJSONObject:value){try? data.write(to:folder.appendingPathComponent("workout-scheduling-status.json"),options:[.atomic,.completeFileProtectionUntilFirstUserAuthentication])}}
 func load(planID:String? = nil)async{guard !busy else{return};busy=true;defer{busy=false;report()};guard let credentials=Vault.read() else{status="Pair with Form first.";return};do{let calendar=Calendar.current,now=Date(),end=calendar.date(byAdding:.day,value:6,to:now)!,formatter=DateFormatter();formatter.calendar=calendar;formatter.dateFormat="yyyy-MM-dd";formatter.locale=Locale(identifier:"en_US_POSIX");formatter.timeZone=calendar.timeZone;var parts=URLComponents(string:credentials.origin+"/api/bridge/workout-plans")!;parts.queryItems=[URLQueryItem(name:"start",value:formatter.string(from:now)),URLQueryItem(name:"end",value:formatter.string(from:end))];if let planID {parts.queryItems?.append(URLQueryItem(name:"id",value:planID))};var request=URLRequest(url:parts.url!);request.timeoutInterval=30;request.setValue("Bearer "+credentials.siteAccess,forHTTPHeaderField:"OAI-Sites-Authorization");request.setValue("Bearer "+credentials.token,forHTTPHeaderField:"Authorization");let(data,response)=try await URLSession.shared.data(for:request);guard (response as? HTTPURLResponse)?.statusCode==200 else{throw PlanError.message("Could not load account plans. Check pairing and account backup.")};queue=try JSONDecoder().decode(WatchPlanQueue.self,from:data);status="Loaded \(queue!.plans.count) workouts for review; \(queue!.skipped.count) sessions remain in Form. \(queue!.later) later sessions wait for their date window."}catch{queue=nil;status=error.localizedDescription}}
 func schedule()async{guard !busy,let queue,!queue.plans.isEmpty else{return};busy=true;results=[];defer{busy=false;report()};guard WorkoutScheduler.isSupported else{status="Apple scheduling is unavailable. Check a compatible Watch is paired.";return};let scheduler=WorkoutScheduler.shared;guard await scheduler.requestAuthorization() == .authorized else{status="Scheduling permission required. Nothing was sent.";return};var count=0
 for item in queue.plans{do{let plan=try item.workout.native();let parts=item.date.split(separator:"-").compactMap{Int($0)};guard parts.count==3 else{throw PlanError.message("Invalid schedule date")};var date=DateComponents();date.calendar=Calendar.current;date.timeZone=Calendar.current.timeZone;date.year=parts[0];date.month=parts[1];date.day=parts[2]
 let before=await scheduler.scheduledWorkouts
 let present=before.contains{$0.plan.id==plan.id && $0.date.year==date.year && $0.date.month==date.month && $0.date.day==date.day}
 if !present {guard before.count<WorkoutScheduler.maxAllowedScheduledWorkoutCount else{throw PlanError.message("Apple scheduled-workout limit reached; existing schedules kept")};await scheduler.schedule(plan,at:date)}
 let after=await scheduler.scheduledWorkouts
 guard after.contains(where:{$0.plan.id==plan.id && $0.date.year==date.year && $0.date.month==date.month && $0.date.day==date.day}) else{throw PlanError.message("Apple scheduler did not confirm this plan")};let ledgerKey="watch.plan."+item.workout.id+"."+item.date
 if let previousID=UserDefaults.standard.string(forKey:ledgerKey),previousID != plan.id.uuidString,let previous=after.first(where:{$0.plan.id.uuidString==previousID && $0.date.year==date.year && $0.date.month==date.month && $0.date.day==date.day}) {await scheduler.remove(previous.plan,at:previous.date)}
 UserDefaults.standard.set(plan.id.uuidString,forKey:ledgerKey)
 count+=1;results.append(item.workout.name+": native schedule confirmed")
 }catch{results.append(item.workout.name+": not scheduled — "+error.localizedDescription)}}
 status="Apple scheduler confirmed \(count) of \(queue.plans.count) plans. Check the native Workout app on your Watch; delivery is not verified by Form."
 }
}
struct WatchPlanningView:View {
 var planID:String? = nil
 @StateObject private var planner=WatchPlanner()
 var body:some View {
  Form {
   Section("Apple Watch scheduling") {
    Text(planner.status)
    Button("Load current Form plans"){Task{await planner.load(planID:planID)}}.disabled(planner.busy)
    Button("Authorize & schedule supported workouts"){Task{await planner.schedule()}}.disabled(planner.busy||(planner.queue?.plans.isEmpty ?? true))
   }
   if let queue=planner.queue {
    Section("Workouts for review") {
     ForEach(Array(queue.plans.enumerated()),id:\.offset) { _,item in
      VStack(alignment:.leading){Text(item.workout.name);Text(item.date).font(.caption);Text(item.workout.notes).font(.footnote);if item.workout.watchMode=="session-only" {Text("Basic open-goal activity tracking only. Exercise guidance stays in Form; the Watch may show Apple's activity label.").font(.footnote).foregroundStyle(.secondary)};DisclosureGroup("Form instructions"){ForEach(Array(item.workout.segments.enumerated()),id:\.offset){_,s in Text(s.name+" · "+String(s.repeat)+" sets · "+s.instructions).font(.footnote)}}}
     }
    }
    Section("Kept in Form") {
     ForEach(Array(queue.skipped.enumerated()),id:\.offset) { _,item in
      Text(item.date+" · "+item.name+" — "+item.reason).font(.footnote)
     }
    }
   }
   Section("Native confirmation") {
    ForEach(Array(planner.results.enumerated()),id:\.offset) { _,result in Text(result).font(.footnote) }
   }
   Section {
    Text("Uses your account-backed program dates and substitutions. Save current browser entries to account backup before loading. Reopen and load each week for later sessions. Exercise sets and unsupported targets remain in Form. Scheduling does not mark workouts completed.").font(.footnote)
   }
  }.navigationTitle("Apple Watch").task{await planner.load(planID:planID)}
 }
}
