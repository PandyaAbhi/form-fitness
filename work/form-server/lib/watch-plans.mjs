import '../public/form/program-data.js';
import '../public/form/workout-model.js';
import '../public/form/workout-catalog.js';
export function watchPlans(entries,start,end){
 if(!/^\d{4}-\d{2}-\d{2}$/.test(start)||!/^\d{4}-\d{2}-\d{2}$/.test(end)||!Number.isFinite(Date.parse(start))||!Number.isFinite(Date.parse(end))||new Date(start).toISOString().slice(0,10)!==start||new Date(end).toISOString().slice(0,10)!==end||end<start||Date.parse(end)-Date.parse(start)>7*86400000)throw Error('Invalid date window');
 return globalThis.FormWatchCatalog.upcoming(entries,start,end);
}
