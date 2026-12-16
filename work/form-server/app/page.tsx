import {requireChatGPTUser} from './chatgpt-auth';
import FormClient from './form-client';
export const dynamic='force-dynamic';
export default async function Page(){const user=await requireChatGPTUser('/');return <FormClient userId={user.userId}/>}