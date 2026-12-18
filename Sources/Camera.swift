import AppKit
import AVFoundation
import CoreImage
import MetalKit
import CoreMedia

struct Settings {
    var sharp: Double = 0.18
    var noise: Double = 0.01
    var contrast: Double = 1.02
    var gamma: Double = 1.0
    var warmth: Double = 0
    var saturation: Double = 1
}
func enhance(_ image: CIImage, _ p: Settings) -> CIImage {
    var x = image
    if p.noise > 0 { x = x.applyingFilter("CINoiseReduction", parameters:["inputNoiseLevel":p.noise,"inputSharpness":0.4]) }
    x = x.applyingFilter("CIColorControls", parameters:[kCIInputContrastKey:p.contrast,kCIInputSaturationKey:p.saturation])
    if abs(p.gamma-1)>0.001 { x = x.applyingFilter("CIGammaAdjust", parameters:["inputPower":p.gamma]) }
    if abs(p.warmth)>1 { x = x.applyingFilter("CITemperatureAndTint", parameters:["inputNeutral":CIVector(x:6500,y:0),"inputTargetNeutral":CIVector(x:6500+p.warmth,y:0)]) }
    if p.sharp>0 { x = x.applyingFilter("CISharpenLuminance", parameters:[kCIInputSharpnessKey:p.sharp]) }
    return x.cropped(to:image.extent)
}
final class Engine: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, MTKViewDelegate {
    let gpu: MTLDevice
    let commandQueue: MTLCommandQueue
    let ci: CIContext
    let captureQueue = DispatchQueue(label:"rgl.camera.capture")
    let frameQueue = DispatchQueue(label:"rgl.camera.frames")
    let lock=NSLock()
    var session: AVCaptureSession?
    private var frame: CVPixelBuffer?
    private var settings=Settings()
    private var generation=0
    var onStatus: ((String)->Void)?
    var onFrame: ((Int,Int,Double)->Void)?
    private var count=0
    private var last=CFAbsoluteTimeGetCurrent()
    init?(gpu:MTLDevice) {
        guard let q=gpu.makeCommandQueue() else{return nil}
        self.gpu=gpu;commandQueue=q;ci=CIContext(mtlDevice:gpu,options:[.cacheIntermediates:false])
        super.init()
    }
    func update(_ p:Settings){lock.lock();settings=p;lock.unlock()}
    func status(_ s:String){DispatchQueue.main.async{self.onStatus?(s)}}
    func stop(){
        lock.lock();generation += 1;lock.unlock()
        captureQueue.async{self.session?.stopRunning();self.session=nil;self.lock.lock();self.frame=nil;self.lock.unlock();self.status("Camera off")}
    }
    func start(width:Int,height:Int){
        lock.lock();generation += 1;let ticket=generation;lock.unlock()
        let auth=AVCaptureDevice.authorizationStatus(for:.video)
        if auth == .notDetermined {
            AVCaptureDevice.requestAccess(for:.video){ok in if ok{self.configure(width,height,ticket)}else{self.status("Camera access denied")}}
        } else if auth == .authorized {configure(width,height,ticket)}
        else{status("Allow camera access in System Settings → Privacy & Security")}
    }
    func configure(_ width:Int,_ height:Int,_ ticket:Int){
        captureQueue.async{
            self.lock.lock();let valid=self.generation==ticket;self.lock.unlock();guard valid else{return}
            self.session?.stopRunning();self.session=nil
            self.lock.lock();self.frame=nil;self.lock.unlock()
            guard let cam=AVCaptureDevice.DiscoverySession(deviceTypes:[.builtInWideAngleCamera],mediaType:.video,position:.unspecified).devices.first else {self.status("Built-in camera not found");return}
            guard let f=cam.formats.first(where:{f in let d=CMVideoFormatDescriptionGetDimensions(f.formatDescription);return d.width==Int32(width)&&d.height==Int32(height)&&f.videoSupportedFrameRateRanges.contains{$0.minFrameRate<=30&&$0.maxFrameRate>=30}}) else{self.status("Mode unavailable");return}
            let s=AVCaptureSession()
            do {
                s.beginConfiguration()
                let input=try AVCaptureDeviceInput(device:cam)
                guard s.canAddInput(input) else{ s.commitConfiguration();self.status("Cannot attach camera");return }
                s.addInput(input)
                let output=AVCaptureVideoDataOutput()
                output.alwaysDiscardsLateVideoFrames=true
                output.videoSettings=[kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA]
                output.setSampleBufferDelegate(self,queue:self.frameQueue)
                guard s.canAddOutput(output) else{s.commitConfiguration();self.status("Video output unavailable");return}
                s.addOutput(output)
                try cam.lockForConfiguration()
                cam.activeFormat=f
                cam.activeVideoMinFrameDuration=CMTime(value:1,timescale:30)
                cam.activeVideoMaxFrameDuration=CMTime(value:1,timescale:30)
                cam.unlockForConfiguration()
                s.commitConfiguration()
                self.session=s;s.startRunning()
                self.status(s.isRunning ? "Preview active • Metal • local only" : "Camera failed to start")
            }catch{self.status("Camera error: "+error.localizedDescription)}
        }
    }
    func captureOutput(_ output:AVCaptureOutput,didOutput sampleBuffer:CMSampleBuffer,from connection:AVCaptureConnection){
        guard let b=CMSampleBufferGetImageBuffer(sampleBuffer) else{return}
        lock.lock();frame=b;lock.unlock()
        count += 1
        let now=CFAbsoluteTimeGetCurrent()
        if now-last>=1 {let fps=Double(count)/(now-last);count=0;last=now;let w=CVPixelBufferGetWidth(b),h=CVPixelBufferGetHeight(b);DispatchQueue.main.async{self.onFrame?(w,h,fps)}}
    }
    func mtkView(_ view:MTKView,drawableSizeWillChange size:CGSize){}
    func draw(in view:MTKView){
        guard let drawable=view.currentDrawable,let cmd=commandQueue.makeCommandBuffer() else{return}
        lock.lock();let b=frame,p=settings;lock.unlock()
        let bounds=CGRect(x:0,y:0,width:drawable.texture.width,height:drawable.texture.height)
        let black=CIImage(color:.black).cropped(to:bounds)
        var result=black
        if let b=b {
            let im=enhance(CIImage(cvPixelBuffer:b),p)
            let scale=min(bounds.width/im.extent.width,bounds.height/im.extent.height)
            let scaled=im.transformed(by:CGAffineTransform(scaleX:scale,y:scale))
            let moved=scaled.transformed(by:CGAffineTransform(translationX:(bounds.width-scaled.extent.width)/2-scaled.extent.minX,y:(bounds.height-scaled.extent.height)/2-scaled.extent.minY))
            result=moved.composited(over:black).cropped(to:bounds)
        }
        ci.render(result,to:drawable.texture,commandBuffer:cmd,bounds:bounds,colorSpace:CGColorSpace(name:CGColorSpace.sRGB)!)
        cmd.present(drawable);cmd.commit()
    }
}
final class App: NSObject, NSApplicationDelegate, NSWindowDelegate {
    var window:NSWindow!
    var engine:Engine!
    var preview:MTKView!
    var status=NSTextField(labelWithString:"Camera off • click Start")
    var metrics=NSTextField(labelWithString:"—")
    let mode=NSPopUpButton()
    let profile=NSPopUpButton()
    var sliders:[NSSlider]=[]
    var labels:[NSTextField]=[]
    var running=false
    var modes:[(Int,Int)]=[]
    func applicationDidFinishLaunching(_ notification:Notification){
        guard let gpu=MTLCreateSystemDefaultDevice(),let e=Engine(gpu:gpu) else{NSApp.terminate(nil);return}
        engine=e
        window=NSWindow(contentRect:NSRect(x:0,y:0,width:1020,height:690),styleMask:[.titled,.closable,.miniaturizable,.resizable],backing:.buffered,defer:false)
        window.title="RGL Camera Enhancer";window.minSize=NSSize(width:800,height:580);window.center();window.delegate=self
        let root=NSView(frame:NSRect(x:0,y:0,width:1020,height:690))
        let heading=NSTextField(labelWithString:"RGL  /  CAMERA ENHANCER")
        heading.frame=NSRect(x:20,y:650,width:750,height:25);heading.font = .systemFont(ofSize:19,weight:.semibold);heading.autoresizingMask=[.width,.minYMargin];root.addSubview(heading)
        preview=MTKView(frame:NSRect(x:20,y:46,width:706,height:590),device:gpu)
        preview.framebufferOnly=false;preview.preferredFramesPerSecond=30;preview.delegate=e;preview.isPaused=true
        preview.autoresizingMask=[.width,.height];root.addSubview(preview)
        let panel=NSView(frame:NSRect(x:744,y:46,width:256,height:590));panel.autoresizingMask=[.minXMargin,.minYMargin];root.addSubview(panel)
        func label(_ text:String,_ y:CGFloat)->NSTextField {let l=NSTextField(labelWithString:text);l.frame=NSRect(x:4,y:y,width:248,height:20);panel.addSubview(l);return l}
        _=label("CAMERA MODE",566)
        if let cam=AVCaptureDevice.DiscoverySession(deviceTypes:[.builtInWideAngleCamera],mediaType:.video,position:.unspecified).devices.first {
 for f in cam.formats where f.videoSupportedFrameRateRanges.contains(where:{$0.minFrameRate<=30 && $0.maxFrameRate>=30}) {
  let d=CMVideoFormatDescriptionGetDimensions(f.formatDescription),w=Int(d.width),h=Int(d.height)
  if !modes.contains(where:{$0.0==w && $0.1==h}){modes.append((w,h))}
 }
 modes.sort{$0.0*$0.1 > $1.0*$1.1}
}
if modes.isEmpty{mode.addItem(withTitle:"No supported built-in camera");mode.isEnabled=false}
for (w,h) in modes {mode.addItem(withTitle:"\(w) × \(h)  /  30 FPS")}
        mode.frame=NSRect(x:0,y:535,width:252,height:30);mode.target=self;mode.action=#selector(changeMode);panel.addSubview(mode)
        _=label("IMAGE PROFILE",508)
        profile.addItems(withTitles:["Natural","Enhanced","Low light","Unfiltered"])
        profile.frame=NSRect(x:0,y:477,width:252,height:30);profile.target=self;profile.action=#selector(changeProfile);panel.addSubview(profile)
        let values:[(String,Double,Double,Double)]=[("Sharpness",0,1.5,0.18),("Noise reduction",0,0.08,0.01),("Contrast",0.7,1.4,1.02),("Gamma",0.6,1.5,1),("Temperature",-1500,1500,0),("Saturation",0,1.6,1)]
        for (i,v) in values.enumerated(){
            let y=CGFloat(442-i*65)
            let l=label(v.0,y);labels.append(l)
            let s=NSSlider(value:v.3,minValue:v.1,maxValue:v.2,target:self,action:#selector(adjust));s.tag=i;s.isContinuous=true
            s.frame=NSRect(x:4,y:y-25,width:244,height:22);sliders.append(s);panel.addSubview(s)
        }
        let startButton=NSButton(title:"Start",target:self,action:#selector(start));startButton.frame=NSRect(x:0,y:14,width:126,height:32);panel.addSubview(startButton)
        let stopButton=NSButton(title:"Stop",target:self,action:#selector(stop));stopButton.frame=NSRect(x:126,y:14,width:126,height:32);panel.addSubview(stopButton)
        status.frame=NSRect(x:20,y:12,width:690,height:20);status.autoresizingMask=[.width];status.font = .systemFont(ofSize:12);root.addSubview(status)
        metrics.frame=NSRect(x:744,y:12,width:256,height:20);metrics.autoresizingMask=[.minXMargin];metrics.font = .monospacedDigitSystemFont(ofSize:12,weight:.medium);root.addSubview(metrics)
        window.contentView=root
        window.minSize=NSSize(width:900,height:712)
        e.onStatus={[weak self] s in guard let self=self else{return};self.status.stringValue=s;if !s.hasPrefix("Preview active"){self.running=false;self.preview.isPaused=true;self.metrics.stringValue="—"}}
        e.onFrame={[weak self] w,h,f in self?.metrics.stringValue="\(w) × \(h)  •  \(String(format:"%.1f",f)) FPS"}
        adjust()
        window.makeKeyAndOrderFront(nil);window.orderFrontRegardless();NSApp.activate(ignoringOtherApps:true);print("RGL UI ready")
    }
    @objc func start(){guard !running,!modes.isEmpty,mode.indexOfSelectedItem>=0 else{status.stringValue="No supported camera mode";return};running=true;preview.isPaused=false;let (w,h)=modes[max(0,mode.indexOfSelectedItem)];status.stringValue="Starting…";engine.start(width:w,height:h)}
    @objc func stop(){running=false;engine.stop();preview.isPaused=true;preview.draw();metrics.stringValue="—";status.stringValue="Camera off"}
    @objc func changeMode(){if running,!modes.isEmpty{let (w,h)=modes[max(0,mode.indexOfSelectedItem)];engine.start(width:w,height:h)}}
    @objc func changeProfile(){
        let a:[[Double]]=[[0.18,0.01,1.02,1,0,1],[0.35,0.015,1.08,0.96,100,1.04],[0.12,0.04,1.03,0.8,150,0.96],[0,0,1,1,0,1]]
        for (i,v) in a[max(0,profile.indexOfSelectedItem)].enumerated(){sliders[i].doubleValue=v}
        adjust()
    }
    @objc func adjust(){let v=sliders.map{$0.doubleValue};guard v.count==6 else{return};engine.update(Settings(sharp:v[0],noise:v[1],contrast:v[2],gamma:v[3],warmth:v[4],saturation:v[5]));let names=["Sharpness","Noise reduction","Contrast","Gamma","Temperature","Saturation"];for i in 0..<6{labels[i].stringValue=names[i]+"  "+String(format:i==4 ? "%.0f K":"%.2f",v[i])}}
    func windowWillClose(_ notification:Notification){stop();NSApp.terminate(nil)}
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool{true}
}
if CommandLine.arguments.contains("--self-test") {
    guard let gpu=MTLCreateSystemDefaultDevice(),let q=gpu.makeCommandQueue(),let cmd=q.makeCommandBuffer() else{fatalError("Metal unavailable")}
    let ctx=CIContext(mtlDevice:gpu)
    let d=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,width:256,height:256,mipmapped:false);d.usage=[.shaderRead,.shaderWrite,.renderTarget];d.storageMode = .shared
    guard let tex=gpu.makeTexture(descriptor:d) else{fatalError("Texture unavailable")}
    let rect=CGRect(x:0,y:0,width:256,height:256)
    let im=CIImage(color:CIColor(red:0.3,green:0.4,blue:0.5)).cropped(to:rect)
    let out=enhance(im,Settings(sharp:0.35,noise:0.02,contrast:1.08,gamma:0.95,warmth:100,saturation:1.04))
    ctx.render(out,to:tex,commandBuffer:cmd,bounds:rect,colorSpace:CGColorSpace(name:CGColorSpace.sRGB)!)
    cmd.commit();cmd.waitUntilCompleted()
    guard cmd.status == .completed else{fatalError("GPU rendering failed")}
    print("PASS Metal/Core Image synthetic frame 256x256; no camera capture")
    exit(0)
}
let app=NSApplication.shared;let delegate=App();app.delegate=delegate;app.setActivationPolicy(.regular);app.run()
