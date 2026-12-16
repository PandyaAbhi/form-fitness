import SwiftUI
import HealthKit
import AuthenticationServices
import CryptoKit
import Security

struct Credentials: Codable { let origin: String; let token: String; let siteAccess: String }
struct HealthSample: Codable {let id:String;let metric:String;let value:Double;let unit:String;let source:String;let start:String;let end:String;let watch:Bool;var dailyTotal:Bool? = nil;var workout:WorkoutResult? = nil}
struct LocalHealthSnapshot: Codable {let records:[HealthSample];let syncedAt:Double}
struct Batch: Codable {let samples:[HealthSample];let deletedIds:[String]}
enum Vault {
 static let query:[String:Any] = [kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:"FormHealthBridge",kSecAttrAccount as String:"pairing"]
 static func read()->Credentials? { var q=query;q[kSecReturnData as String]=true;var item:CFTypeRef?;guard SecItemCopyMatching(q as CFDictionary,&item)==errSecSuccess,let d=item as? Data else{return nil};guard let c=try? JSONDecoder().decode(Credentials.self,from:d) else{return nil};if c.origin=="https://form.example.com" {return Credentials(origin:"https://form.example.com",token:c.token,siteAccess:c.siteAccess)};return c }
 static func save(_ value:Credentials)throws {let data=try JSONEncoder().encode(value);var q=query;SecItemDelete(q as CFDictionary);q[kSecValueData as String]=data;q[kSecAttrAccessible as String]=kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly;guard SecItemAdd(q as CFDictionary,nil)==errSecSuccess else{throw URLError(.cannotCreateFile)}}
 static func remove(){SecItemDelete(query as CFDictionary)}
}
@MainActor final class HealthBridge:NSObject,ObservableObject,ASWebAuthenticationPresentationContextProviding {
 static let shared=HealthBridge()
 @Published var status="Pair this iPhone, then authorize read-only Health access."
 @Published var paired=Vault.read() != nil
 @Published var syncing=false
 @Published var stepsDiagnostic="Step check has not run yet."
 @Published var workoutStatus="Detailed workout import is off. Choose Enable workout import to request read access."
 @Published var weightDiagnostic="Weight read check has not run yet."
 @Published var origin=UserDefaults.standard.string(forKey:"formServerOrigin") ?? "https://form.example.com"
 @Published var serverStatus=""
 @Published var serverInput=UserDefaults.standard.string(forKey:"formServerOrigin") ?? "https://form.example.com"
 func selectServer(){let value=serverInput.trimmingCharacters(in:.whitespacesAndNewlines).trimmingCharacters(in:CharacterSet(charactersIn:"/"));guard let u=URLComponents(string:value),u.scheme=="https",u.host != nil,u.user==nil,u.password==nil,u.query==nil,u.fragment==nil,u.path.isEmpty else{serverStatus="Enter a full HTTPS address without a path or query.";status=serverStatus;return};origin=value;serverInput=value;UserDefaults.standard.set(value,forKey:"formServerOrigin");serverStatus="Address saved. Next, tap Pair with Form below.";status="Server selected. Pair with Form to connect this iPhone. Existing pairing is kept until the new pairing succeeds."}
 private var latestDailySteps:[HealthSample]=[]
 fileprivate let health=HKHealthStore();private var session:ASWebAuthenticationSession?;private var observers:[HKObserverQuery]=[]
 private let types:[HKSampleType] = [HKObjectType.quantityType(forIdentifier:.bodyMass)!,HKObjectType.quantityType(forIdentifier:.height)!,HKObjectType.quantityType(forIdentifier:.stepCount)!,HKObjectType.quantityType(forIdentifier:.appleExerciseTime)!,HKObjectType.workoutType()]
 override init(){super.init();if !UserDefaults.standard.bool(forKey:"verifiedUploadV2"){clearAnchors();UserDefaults.standard.set(true,forKey:"verifiedUploadV2")};if paired{registerObservers()}}
 func presentationAnchor(for session:ASWebAuthenticationSession)->ASPresentationAnchor {UIApplication.shared.connectedScenes.compactMap{($0 as? UIWindowScene)?.keyWindow}.first ?? ASPresentationAnchor()}
 private func base64url(_ data:Data)->String{data.base64EncodedString().replacingOccurrences(of:"+",with:"-").replacingOccurrences(of:"/",with:"_").replacingOccurrences(of:"=",with:"")}
 func pair(){var bytes=[UInt8](repeating:0,count:32);guard SecRandomCopyBytes(kSecRandomDefault,bytes.count,&bytes)==errSecSuccess else{return};let verifier=base64url(Data(bytes)),challenge=base64url(Data(SHA256.hash(data:Data(verifier.utf8))));let url=URL(string:origin+"/bridge?challenge="+challenge)!
 session=ASWebAuthenticationSession(url:url,callbackURLScheme:"formbridge"){[weak self] callback,error in Task{@MainActor in guard let self else{return};guard let callback,error==nil,let fragment=callback.fragment,let c=URLComponents(string:"https://local/?"+fragment)?.queryItems,let code=c.first(where:{$0.name=="code"})?.value,let siteAccess=c.first(where:{$0.name=="siteAccess"})?.value else{self.status="Pairing was cancelled or did not complete.";return};do{var request=URLRequest(url:URL(string:self.origin+"/api/bridge/activate")!);request.httpMethod="POST";request.setValue("Bearer "+siteAccess,forHTTPHeaderField:"OAI-Sites-Authorization");request.setValue("application/json",forHTTPHeaderField:"Content-Type");request.httpBody=try JSONSerialization.data(withJSONObject:["code":code,"verifier":verifier]);let(data,response)=try await URLSession.shared.data(for:request);guard (response as? HTTPURLResponse)?.statusCode==200,let json=try JSONSerialization.jsonObject(with:data) as? [String:Any],let token=json["token"] as? String else{throw URLError(.userAuthenticationRequired)};try Vault.save(Credentials(origin:self.origin,token:token,siteAccess:siteAccess));self.paired=true;self.clearAnchors();self.status="Paired. Tap Authorize Health to choose read permissions."}catch{self.status="Pairing failed: "+error.localizedDescription}}}
 session?.presentationContextProvider=self;session?.prefersEphemeralWebBrowserSession=false;session?.start()
 }
 func authorize()async{guard paired,HKHealthStore.isHealthDataAvailable() else{status="Pair the iPhone first. HealthKit requires a supported iPhone.";return};do{try await health.requestAuthorization(toShare:[],read:Set(types));registerObservers();for type in types{try await health.enableBackgroundDelivery(for:type,frequency:.hourly)};status="Health permission request completed. iOS does not reveal which read permissions were granted.";await sync()}catch{status="Health setup: "+error.localizedDescription}}
 private func registerObservers(){guard observers.isEmpty else{return};for type in types{let q=HKObserverQuery(sampleType:type,predicate:nil){[weak self] _,completion,error in Task{@MainActor in defer{completion()};guard error==nil,let self else{return};await self.sync()}};health.execute(q);observers.append(q)}}
 fileprivate func anchorKey(_ type:HKSampleType)->String{"anchor."+type.identifier}
 private func clearAnchors(){for t in types{UserDefaults.standard.removeObject(forKey:anchorKey(t))}}
 func forget()async{for q in observers{health.stop(q)};observers=[];try? await health.disableAllBackgroundDelivery();Vault.remove();clearAnchors();paired=false;status="Disconnected on this iPhone. Revoke the device in Form to invalidate its server token. Existing imported data stays until deleted in Form."}
 private func page(_ type:HKSampleType,anchor:HKQueryAnchor?)async throws->([HKSample],[HKDeletedObject],HKQueryAnchor?){try await withCheckedThrowingContinuation{continuation in let start=Calendar.current.date(byAdding:.day,value:-90,to:Date())!;let predicate=[HKQuantityTypeIdentifier.height.rawValue,HKQuantityTypeIdentifier.bodyMass.rawValue].contains(type.identifier) ? nil : HKQuery.predicateForSamples(withStart:start,end:nil,options:[]);let query=HKAnchoredObjectQuery(type:type,predicate:predicate,anchor:anchor,limit:type==HKObjectType.workoutType() ? 50:500){_,samples,deleted,next,error in if let error{continuation.resume(throwing:error)}else{continuation.resume(returning:(samples ?? [],deleted ?? [],next))}};health.execute(query)}}
 fileprivate func convert(_ sample:HKSample)->HealthSample?{let source=sample.sourceRevision.source.name,watch=(sample.device?.model?.localizedCaseInsensitiveContains("watch") == true)||source.localizedCaseInsensitiveContains("watch");let format=ISO8601DateFormatter();format.timeZone = .current;let start=format.string(from:sample.startDate),end=format.string(from:sample.endDate);if let quantity=sample as? HKQuantitySample{let metric:String,unit:String,value:Double;switch quantity.quantityType.identifier{case HKQuantityTypeIdentifier.bodyMass.rawValue:metric="weight";unit="kg";value=quantity.quantity.doubleValue(for:.gramUnit(with:.kilo));case HKQuantityTypeIdentifier.height.rawValue:metric="height";unit="cm";value=quantity.quantity.doubleValue(for:.meterUnit(with:.centi));case HKQuantityTypeIdentifier.stepCount.rawValue:guard watch else{return nil};metric="steps";unit="count";value=quantity.quantity.doubleValue(for:.count());case HKQuantityTypeIdentifier.appleExerciseTime.rawValue:guard watch else{return nil};metric="activeMinutes";unit="min";value=quantity.quantity.doubleValue(for:.minute());default:return nil};return HealthSample(id:sample.uuid.uuidString,metric:metric,value:value,unit:unit,source:source,start:start,end:end,watch:watch)};if let workout=sample as? HKWorkout,watch{return HealthSample(id:sample.uuid.uuidString,metric:"workout",value:workout.duration/60,unit:"min",source:source,start:start,end:end,watch:true)};return nil}
 func diagnoseWeight()async{let type=HKObjectType.quantityType(forIdentifier:.bodyMass)!;let result:([HKSample],String?)=await withCheckedContinuation{continuation in let q=HKSampleQuery(sampleType:type,predicate:nil,limit:20,sortDescriptors:[NSSortDescriptor(key:HKSampleSortIdentifierStartDate,ascending:false)]){_,samples,error in continuation.resume(returning:(samples ?? [],error?.localizedDescription))};health.execute(q)};if let error=result.1{weightDiagnostic="Weight read error: "+error}else if result.0.isEmpty{weightDiagnostic="No readable weight records. In iPhone Settings → Health → Data Access & Devices → Form Bridge, allow Weight. iOS does not reveal whether read access was denied."}else{let sources=Array(Set(result.0.map{$0.sourceRevision.source.name})).sorted().joined(separator:", ");weightDiagnostic="Can read \(result.0.count) recent weight records. Sources: "+sources}}
 private func uploadDailySteps(_ credentials:Credentials)async throws {
 let calendar=Calendar.current,today=calendar.startOfDay(for:Date()),start=calendar.date(byAdding:.day,value:-13,to:today)!,type=HKObjectType.quantityType(forIdentifier:.stepCount)!
 let rows:[HealthSample]=try await withCheckedThrowingContinuation{continuation in
 let query=HKStatisticsCollectionQuery(quantityType:type,quantitySamplePredicate:HKQuery.predicateForSamples(withStart:start,end:Date(),options:[]),options:.cumulativeSum,anchorDate:today,intervalComponents:DateComponents(day:1))
 query.initialResultsHandler={_,collection,error in
 if let error{continuation.resume(throwing:error);return}
 guard let collection else{continuation.resume(throwing:URLError(.cannotParseResponse));return}
 let iso=ISO8601DateFormatter();iso.timeZone=calendar.timeZone
 var rows:[HealthSample]=[]
 collection.enumerateStatistics(from:start,to:Date()){statistics,_ in
 guard let quantity=statistics.sumQuantity() else{return}
 let begin=calendar.startOfDay(for:statistics.startDate),end=calendar.date(byAdding:.day,value:1,to:begin)!.addingTimeInterval(-1),date=String(iso.string(from:begin).prefix(10))
 rows.append(HealthSample(id:"health-steps-"+date,metric:"steps",value:quantity.doubleValue(for:.count()),unit:"count",source:"Apple Health daily total",start:iso.string(from:begin),end:iso.string(from:end),watch:false,dailyTotal:true))
 }
 continuation.resume(returning:rows)
 };health.execute(query)
 }
 var request=URLRequest(url:URL(string:credentials.origin+"/api/bridge/sync")!);request.httpMethod="POST";request.timeoutInterval=30;request.setValue("Bearer "+credentials.siteAccess,forHTTPHeaderField:"OAI-Sites-Authorization");request.setValue("Bearer "+credentials.token,forHTTPHeaderField:"Authorization");request.setValue("application/json",forHTTPHeaderField:"Content-Type");request.httpBody=try JSONEncoder().encode(Batch(samples:rows,deletedIds:[]))
 let(data,response)=try await URLSession.shared.data(for:request)
 guard let http=response as? HTTPURLResponse,http.statusCode==200,let ack=try JSONSerialization.jsonObject(with:data) as? [String:Any],ack["accepted"] as? Int == rows.count else{throw NSError(domain:"FormBridge",code:1,userInfo:[NSLocalizedDescriptionKey:"Daily step total upload was not confirmed. Update Form and try again."])}
 latestDailySteps=rows
 let localDate=String({let f=ISO8601DateFormatter();f.timeZone = .current;return f.string(from:today)}().prefix(10))
 let current=rows.first{String($0.start.prefix(10))==localDate}
 stepsDiagnostic=current.map{"Apple Health steps read and uploaded today: \(Int($0.value)). Updated \(Date().formatted(date:.omitted,time:.shortened))."} ?? "No readable step total today. Check Steps permission in Health."
 let check:[String:Any] = ["date":localDate,"steps":current.map{Int($0.value)} ?? -1,"uploaded":true,"checkedAt":Date().timeIntervalSince1970]
 if let folder=FileManager.default.urls(for:.documentDirectory,in:.userDomainMask).first,let data=try? JSONSerialization.data(withJSONObject:check){try? data.write(to:folder.appendingPathComponent("step-sync-check.json"),options:[.atomic,.completeFileProtectionUntilFirstUserAuthentication])}

 }
 private func saveLocalHealthSnapshot()async throws {
 var records=latestDailySteps
 for identifier in [HKQuantityTypeIdentifier.bodyMass,.height,.appleExerciseTime] {
 let type=HKObjectType.quantityType(forIdentifier:identifier)!
 let samples:[HKSample]=try await withCheckedThrowingContinuation{continuation in
 let query=HKSampleQuery(sampleType:type,predicate:nil,limit:1000,sortDescriptors:[NSSortDescriptor(key:HKSampleSortIdentifierStartDate,ascending:false)]){_,samples,error in
 if let error{continuation.resume(throwing:error)}else{continuation.resume(returning:samples ?? [])}
 };health.execute(query)
 }
 records.append(contentsOf:samples.compactMap(convert))
 }
 if UserDefaults.standard.bool(forKey:"workoutDetailsEnabled") {
 let workouts:[HKSample]=try await withCheckedThrowingContinuation{continuation in
 let start=Calendar.current.date(byAdding:.day,value:-90,to:Date())!
 let q=HKSampleQuery(sampleType:HKObjectType.workoutType(),predicate:HKQuery.predicateForSamples(withStart:start,end:nil,options:[]),limit:1000,sortDescriptors:[NSSortDescriptor(key:HKSampleSortIdentifierStartDate,ascending:false)]){_,samples,error in if let error{continuation.resume(throwing:error)}else{continuation.resume(returning:samples ?? [])}};health.execute(q)
 };records.append(contentsOf:await detailedSamples(workouts))
 }
 let snapshot=LocalHealthSnapshot(records:records,syncedAt:Date().timeIntervalSince1970*1000)
 let folder=FileManager.default.urls(for:.documentDirectory,in:.userDomainMask).first!
 try JSONEncoder().encode(snapshot).write(to:folder.appendingPathComponent("form-health-latest.json"),options:[.atomic,.completeFileProtectionUntilFirstUserAuthentication])
 }
 func sync()async{guard !syncing,let credentials=Vault.read() else{return};syncing=true;defer{syncing=false};await diagnoseWeight();var weightSent=0;var heightSent=0;do{try await uploadDailySteps(credentials);for type in types{var anchor:HKQueryAnchor?;if let data=UserDefaults.standard.data(forKey:anchorKey(type)){anchor=try? NSKeyedUnarchiver.unarchivedObject(ofClass:HKQueryAnchor.self,from:data)};for _ in 0..<30{let(samples,deleted,next)=try await page(type,anchor:anchor);let batch=Batch(samples:await detailedSamples(samples),deletedIds:deleted.map{$0.uuid.uuidString});var request=URLRequest(url:URL(string:credentials.origin+"/api/bridge/sync")!);request.httpMethod="POST";request.timeoutInterval=20;request.setValue("Bearer "+credentials.siteAccess,forHTTPHeaderField:"OAI-Sites-Authorization");request.setValue("Bearer "+credentials.token,forHTTPHeaderField:"Authorization");request.setValue("application/json",forHTTPHeaderField:"Content-Type");request.httpBody=try JSONEncoder().encode(batch);let(data,response)=try await URLSession.shared.data(for:request);guard let http=response as? HTTPURLResponse else{throw URLError(.badServerResponse)};let ack=try? JSONSerialization.jsonObject(with:data) as? [String:Any];guard http.statusCode==200,http.value(forHTTPHeaderField:"Content-Type")?.contains("application/json")==true,let accepted=ack?["accepted"] as? Int,accepted==batch.samples.count else{let detail=(ack?["error"] as? String) ?? "The server did not confirm this upload. Pair again if a sign-in page was returned.";throw NSError(domain:"FormBridge",code:http.statusCode,userInfo:[NSLocalizedDescriptionKey:detail])};weightSent += batch.samples.filter{$0.metric=="weight"}.count;heightSent += batch.samples.filter{$0.metric=="height"}.count;if let next{let saved=try NSKeyedArchiver.archivedData(withRootObject:next,requiringSecureCoding:true);UserDefaults.standard.set(saved,forKey:anchorKey(type))};anchor=next;if samples.count+deleted.count<(type==HKObjectType.workoutType() ? 50:500){break}}};try await saveLocalHealthSnapshot();workoutStatus=UserDefaults.standard.bool(forKey:"workoutDetailsEnabled") ? "Workout sync confirmed by the server. Missing metrics may be unavailable or not permitted.":"Detailed workout import is off.";status="Server confirmed sync at "+Date().formatted(date:.omitted,time:.shortened)+". Uploaded this run: \(weightSent) weight records, \(heightSent) height records. Includes refreshed Apple Health daily step totals. Zero weight/height records may mean no new records; see the weight read check below."}catch{status="Not synced: "+error.localizedDescription+". Unlock your phone and try Sync now. Pair again if authorization expired. Saved anchors are retried."}}
}
@main struct BridgeApp:App {
 @StateObject private var bridge=HealthBridge.shared
 @State private var showWatchPlanning=false
 @State private var requestedPlan:String?
 var body:some Scene{WindowGroup{NavigationStack{Form{Section {Image("BridgeLogo").resizable().scaledToFit().frame(width:130,height:130).frame(maxWidth:.infinity).accessibilityLabel("Form Health Bridge")};Section("Form server"){TextField("HTTPS Form address",text:$bridge.serverInput).textInputAutocapitalization(.never).autocorrectionDisabled();Button("Use this server"){bridge.selectServer();UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),to:nil,from:nil,for:nil)};if !bridge.serverStatus.isEmpty {Text(bridge.serverStatus).font(.callout).accessibilityIdentifier("server-selection-status")};Text("Selected server: "+bridge.origin).font(.footnote).textSelection(.enabled);Text("Saving the address does not pair this iPhone. Tap Pair with Form next. For a private Tailscale address, keep Tailscale connected on your iPhone and Mac, and keep the Mac awake and online.").font(.footnote)};Section("Connect"){Text(bridge.status);Text(bridge.weightDiagnostic).font(.footnote);Text(bridge.stepsDiagnostic).font(.footnote);Button("Pair with Form"){bridge.pair()};Button("Authorize read-only Health access"){Task{await bridge.authorize()}}.disabled(!bridge.paired);Button(bridge.syncing ? "Syncing…":"Sync now"){Task{await bridge.sync()}}.disabled(!bridge.paired||bridge.syncing)};Section("Completed workouts"){Text(bridge.workoutStatus);Button("Enable workout import / review permissions"){Task{await bridge.authorizeWorkoutDetails()}}.disabled(!bridge.paired||bridge.syncing);Text("Read-only workouts, running distance, active energy and heart-rate summaries. No routes or Health writes. Missing metrics stay blank. Reads the last 90 days; UUIDs prevent duplicate uploads.").font(.footnote)};Section("Workout planning"){NavigationLink("Send plans to Apple Watch"){WatchPlanningView()}};Section("Automatic updates"){Text("iOS schedules background delivery. Sync may wait until the phone is unlocked or the app is opened. Keep Health access enabled and avoid force-quitting the bridge.");Text("Reads permitted Apple Health weight and height plus merged Apple Health daily steps and Apple Watch exercise/workouts. Weight source names are preserved; choose your preferred source in Form. No Health data is written. Oura stays the recovery source.")};Section{Link("Open Form",destination:URL(string:bridge.origin)!);Button("Disconnect this iPhone",role:.destructive){Task{await bridge.forget()}}}}.navigationTitle("Form Health Bridge").onOpenURL { url in
 guard url.scheme == "formbridge" else { return }
 if url.host == "workouts" {requestedPlan=URLComponents(url:url,resolvingAgainstBaseURL:false)?.queryItems?.first(where:{$0.name=="id"})?.value;showWatchPlanning=true}
 else if url.host == "sync" {Task { await bridge.sync() }}
 }.sheet(isPresented:$showWatchPlanning){NavigationStack{WatchPlanningView(planID:requestedPlan)}}}.task{if bridge.paired{await bridge.sync()}}}}
}

struct WorkoutEventRecord:Codable {let kind:Int;let start:String;let end:String}
struct WorkoutResult:Codable {
 let activity:Int;let name:String;let durationSeconds:Double;let distanceMeters:Double?;let activeEnergyKcal:Double?;let averageHeartRate:Double?;let minimumHeartRate:Double?;let maximumHeartRate:Double?;let events:[WorkoutEventRecord]
}
extension HealthBridge {
 func authorizeWorkoutDetails()async {
  guard paired,HKHealthStore.isHealthDataAvailable(),!syncing else{return}
  let reads:Set<HKObjectType>=[HKObjectType.workoutType(),HKObjectType.quantityType(forIdentifier:.heartRate)!,HKObjectType.quantityType(forIdentifier:.activeEnergyBurned)!,HKObjectType.quantityType(forIdentifier:.distanceWalkingRunning)!]
  do {try await health.requestAuthorization(toShare:[],read:reads);UserDefaults.standard.set(true,forKey:"workoutDetailsEnabled");UserDefaults.standard.removeObject(forKey:anchorKey(HKObjectType.workoutType()));workoutStatus="Read request completed. iOS keeps permission choices private; importing readable workouts.";await sync()}
  catch {workoutStatus="Workout access request failed: "+error.localizedDescription}
 }
 private func heartStatistics(_ workout:HKWorkout)async->HKStatistics? {
  await withCheckedContinuation {continuation in
   let type=HKQuantityType.quantityType(forIdentifier:.heartRate)!
   let query=HKStatisticsQuery(quantityType:type,quantitySamplePredicate:HKQuery.predicateForObjects(from:workout),options:[.discreteAverage,.discreteMin,.discreteMax]){_,stats,_ in continuation.resume(returning:stats)}
   health.execute(query)
  }
 }
 func detailedSamples(_ samples:[HKSample])async->[HealthSample] {
  var result:[HealthSample]=[]
  for sample in samples {
   guard var row=convert(sample) else{continue}
   if UserDefaults.standard.bool(forKey:"workoutDetailsEnabled"),let w=sample as? HKWorkout {
    let hr=await heartStatistics(w),unit=HKUnit.count().unitDivided(by:.minute()),iso=ISO8601DateFormatter();iso.timeZone = .current
    let names:[HKWorkoutActivityType:String]=[.running:"Run",.walking:"Walk",.cycling:"Cycling",.traditionalStrengthTraining:"Strength training",.functionalStrengthTraining:"Functional strength",.highIntensityIntervalTraining:"Interval training",.mixedCardio:"Mixed cardio",.crossTraining:"Cross training",.swimming:"Swimming"]
    let energy=w.statistics(for:HKQuantityType.quantityType(forIdentifier:.activeEnergyBurned)!)?.sumQuantity()?.doubleValue(for:.kilocalorie())
    row.workout=WorkoutResult(activity:Int(w.workoutActivityType.rawValue),name:names[w.workoutActivityType] ?? "Apple Watch workout",durationSeconds:w.duration,distanceMeters:w.totalDistance?.doubleValue(for:.meter()),activeEnergyKcal:energy,averageHeartRate:hr?.averageQuantity()?.doubleValue(for:unit),minimumHeartRate:hr?.minimumQuantity()?.doubleValue(for:unit),maximumHeartRate:hr?.maximumQuantity()?.doubleValue(for:unit),events:(w.workoutEvents ?? []).prefix(200).map{WorkoutEventRecord(kind:Int($0.type.rawValue),start:iso.string(from:$0.dateInterval.start),end:iso.string(from:$0.dateInterval.end))})
   }
   result.append(row)
  }
  return result
 }
}
