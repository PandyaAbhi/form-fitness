import Foundation
import Vision
import ImageIO
let data=FileHandle.standardInput.readDataToEndOfFile()
guard !data.isEmpty && data.count<=4_000_000 else { fputs("Choose a smaller image.\n",stderr);exit(1) }
do {
 let request=VNRecognizeTextRequest()
 request.recognitionLevel = .fast
 request.usesCPUOnly = true
 request.usesLanguageCorrection = false
 request.recognitionLanguages = ["en-US"]
 let handler=VNImageRequestHandler(data:data,options:[:])
 try handler.perform([request])
 let text=(request.results ?? []).compactMap{$0.topCandidates(1).first?.string}.joined(separator:"\n")
 let out=try JSONSerialization.data(withJSONObject:["text":text])
 FileHandle.standardOutput.write(out)
} catch { fputs("Text could not be read from this image.\n",stderr);exit(1) }
