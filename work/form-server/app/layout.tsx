import type {Metadata,Viewport} from 'next';
export const metadata:Metadata={
 title:'Form — Your training, in focus',
 description:'A personal home for strength, consistency and recovery.',
 applicationName:'Form',
 manifest:'/manifest.webmanifest',
 icons:{icon:[{url:'/favicon.svg?v=9',type:'image/svg+xml'},{url:'/icons/form-32-v9.png',sizes:'32x32',type:'image/png'}],apple:[{url:'/apple-touch-icon.png?v=9',sizes:'180x180',type:'image/png'}]},
 appleWebApp:{capable:true,title:'Form',statusBarStyle:'default'}
};
export const viewport:Viewport={width:'device-width',initialScale:1,viewportFit:'cover',themeColor:'#355e43'};
export default function RootLayout({children}:{children:React.ReactNode}){return <html lang="en"><body>{children}</body></html>}
