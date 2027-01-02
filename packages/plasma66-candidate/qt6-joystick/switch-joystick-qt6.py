"""Qt 6 analog calibration for supported Switch joydev devices.
Collect raw evdev samples without writes; commit once, only after a complete sweep.
"""
import os, fcntl, struct, time, statistics
from PyQt6.QtCore import QTimer, Qt
from PyQt6.QtWidgets import QApplication, QDialog, QVBoxLayout, QHBoxLayout, QLabel, QProgressBar, QPushButton

ANALOG = {0, 1, 2, 3, 4, 5}

def coefficients(info, center_samples, lows, highs, previous):
    result=[dict(coef=list(x["coef"]),prec=x["prec"],type=x["type"]) for x in previous]
    for i,(center,low,high) in enumerate(zip(center_samples,lows,highs)):
        code,minimum,maximum,fuzz,flat=info[i]
        if code not in ANALOG:
            continue
        width=maximum-minimum
        if width<=0 or flat<0 or not center:
            raise ValueError("Invalid driver axis range")
        mid=round(statistics.median(center))
        if max(center)-min(center)>max(4*fuzz,2*flat,width*.035):
            raise ValueError("The sticks moved during center measurement")
        if abs(mid-(minimum+maximum)/2)>width*.25:
            raise ValueError("A stick is too far from its neutral position")
        if not (minimum<=low<mid-flat<=mid+flat<high<=maximum):
            raise ValueError("Move both sticks through their full range")
        if (mid-low)<(mid-minimum)*.65 or (high-mid)<(maximum-mid)*.65:
            raise ValueError("Move both sticks through their full range")
        result[i]=dict(coef=[mid-flat,mid+flat,(1<<29)//(mid-flat-low),(1<<29)//(high-mid-flat)],prec=fuzz,type=1)
    return result

def open_raw(api,device,fd,axes):
    real,name,_=device
    sysdev=(api["SYS"]/real.name/"device").resolve(strict=True)
    evs=[p for p in sysdev.glob("event[0-9]*") if (api["SYS"]/p.name/"device").resolve(strict=True)==sysdev]
    if len(evs)!=1:
        raise RuntimeError("Cannot uniquely identify the controller event device")
    event=api["DEV"]/evs[0].name
    evfd=os.open(event,os.O_RDONLY|os.O_NONBLOCK|os.O_CLOEXEC)
    try:
        opened=bytearray(128)
        fcntl.ioctl(evfd,0x80004506 | (len(opened)<<16),opened,True)
        if bytes(opened).split(b"\0",1)[0].decode()!=name or api["describe"](real)!=device:
            raise RuntimeError("Controller identity changed")
        axis_map=bytearray(64)
        fcntl.ioctl(fd,0x80406a32,axis_map,True)
        codes=list(axis_map[:axes])
        if len(set(codes))!=axes or any(c>=64 for c in codes) or sum(c in ANALOG for c in codes)<2:
            raise RuntimeError("Unsupported analog axis mapping")
        def read():
            values=[]
            for c in codes:
                buf=bytearray(24)
                fcntl.ioctl(evfd,0x80184540+c,buf,True)
                values.append(struct.unpack("=6i",buf))
            return values
        current=read()
        info=[(c,a[1],a[2],a[3],a[4]) for c,a in zip(codes,current)]
        return evfd,info,lambda:[a[0] for a in read()]
    except BaseException:
        os.close(evfd);raise

class Wizard(QDialog):
    def __init__(self,name,info,read,previous,tr=True):
        super().__init__()
        self.info,self.read,self.previous,self.tr=info,read,previous,tr
        self.result_values=None;self.error=None;self.phase="ready";self.samples=[[] for _ in info]
        self.lo=[];self.hi=[]
        self.setWindowTitle(self.t("Joystick kalibrasyonu","Joystick calibration"))
        self.resize(640,340)
        box=QVBoxLayout(self);box.addWidget(QLabel(name))
        self.label=QLabel(self.t("Çubukları serbest bırakın, ardından Başla'ya basın.","Release both sticks, then press Start."));self.label.setWordWrap(True);box.addWidget(self.label)
        self.bars=[]
        for i,(code,minimum,maximum,_,_) in enumerate(info):
            if code not in ANALOG:continue
            row=QHBoxLayout();row.addWidget(QLabel(self.t("Eksen ","Axis ")+str(i+1)))
            bar=QProgressBar();bar.setRange(minimum,maximum);bar.setTextVisible(False);row.addWidget(bar,1);box.addLayout(row);self.bars.append((i,bar))
        box.addStretch(1)
        row=QHBoxLayout();row.addStretch(1);self.cancel=QPushButton(self.t("Vazgeç","Cancel"));self.cancel.clicked.connect(self.reject);row.addWidget(self.cancel)
        self.go=QPushButton(self.t("Başla","Start"));self.go.clicked.connect(self.advance);row.addWidget(self.go);box.addLayout(row)
        self.timer=QTimer(self);self.timer.timeout.connect(self.tick);self.timer.start(40)
    def t(self,tr,en):return tr if self.tr else en
    def advance(self):
        if self.phase=="ready":
            self.samples=[[] for _ in self.info];self.phase="center";self.started=time.monotonic()
            self.go.setEnabled(False);self.label.setText(self.t("Çubuklara dokunmayın…","Keep both sticks untouched…"))
        elif self.phase=="range":
            try:
                self.result_values=coefficients(self.info,self.samples,self.lo,self.hi,self.previous)
            except ValueError:
                return
            self.accept()
    def tick(self):
        try:
            current=self.read()
            if len(current)!=len(self.info):raise RuntimeError("Controller identity changed")
            for i,b in self.bars:b.setValue(current[i])
            if self.phase=="center":
                for i,v in enumerate(current):self.samples[i].append(v)
                if time.monotonic()-self.started>=1.5:
                    for i,(code,minimum,maximum,fuzz,flat) in enumerate(self.info):
                        if code in ANALOG:
                            s=self.samples[i];mid=round(statistics.median(s))
                            if max(s)-min(s)>max(4*fuzz,2*flat,(maximum-minimum)*.035) or abs(mid-(minimum+maximum)/2)>(maximum-minimum)*.25:
                                self.phase="ready";self.go.setEnabled(True)
                                self.label.setText(self.t("Merkez ölçümü geçersiz. Çubukları bırakıp tekrar başlayın.","Invalid center sample. Release the sticks and restart."));return
                    self.phase="range";self.lo=list(current);self.hi=list(current)
                    self.label.setText(self.t("Her iki çubuğu da tüm yönlerde sonuna kadar hareket ettirin.","Move both sticks fully in every direction."))
                    self.go.setText(self.t("Bitir","Finish"))
            if self.phase=="range":
                self.lo=[min(a,b) for a,b in zip(self.lo,current)];self.hi=[max(a,b) for a,b in zip(self.hi,current)]
                try:coefficients(self.info,self.samples,self.lo,self.hi,self.previous);ok=True
                except ValueError:ok=False
                self.go.setEnabled(ok)
        except (OSError,RuntimeError,ValueError) as e:
            self.error=e;self.timer.stop();self.reject()

def calibrate(api,selection=None):
    devices=api["discover"]()
    if selection:devices=[d for d in devices if d[0]==api["Path"](selection).resolve()]
    if not devices:raise RuntimeError("No supported joystick connected")
    if len(devices)!=1:raise RuntimeError("Connect one controller or select a controller explicitly.")
    device=devices[0];fd,axes=api["open_checked"](device)
    evfd=None
    try:
        previous=api["read_values"](fd,axes)
        evfd,info,read=open_raw(api,device,fd,axes)
        app=QApplication.instance() or QApplication(["switch-joystick-calibration"])
        dialog=Wizard(device[1],info,read,previous,api["notification_language"]()=="tr")
        if dialog.exec()!=QDialog.DialogCode.Accepted:
            if dialog.error:raise dialog.error
            return ["Calibration unchanged"]
        values=dialog.result_values
        api["validate"](values,axes)
        if api["describe"](device[0])!=device:raise RuntimeError("Controller identity changed")
        if values==previous:return ["Calibration unchanged"]
        # No writes before successful, user-confirmed complete samples.
        try:
            api["apply"](fd,axes,values)
            api["save_profile"](device,fd,axes)
        except BaseException:
            api["apply"](fd,axes,previous)
            raise
        return [f"{device[1]}: saved {axes} axes"]
    finally:
        if evfd is not None:os.close(evfd)
        os.close(fd)
