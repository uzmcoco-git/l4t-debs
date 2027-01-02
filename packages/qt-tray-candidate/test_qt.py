from pathlib import Path
import runpy, sys, types, hashlib
from PyQt5.QtCore import QTimer
from PyQt5.QtGui import QPalette,QColor
root=Path(__file__).parent
source=root/"switch-bsp-indicator"
m=runpy.run_path(str(source))
assert hashlib.sha256(m["SWITCH_SVG"]).hexdigest()==(root/"icon-sha256").read_text().strip()
assert not any(x in source.read_text() for x in ("import gi","AppIndicator3","gtk.main"))
events=[]
warnings=[]
state=dict(auto=0,charge=0,color=3,chg_support=1,color_support=1)
class Backend:
    def __init__(self,kind,choices,current):
        self.kind,self.choices,self.current=kind,choices,current
    def get_modes(self):
        return [types.SimpleNamespace(id=k,name=n) for k,n in self.choices]
    power_modes=get_modes
    fan_modes=get_modes
    chg_modes=get_modes
    def cur_mode(self):
        return str(state["charge"]) if self.kind=="charge" else self.current
    def set_mode(self,k,args):
        events.append((self.kind,k,args))
        if self.kind=="charge": state["charge"]=int(k)
        else:self.current=k
        return True
p=Backend("power",[(r[0],r[1]) for r in m["POWER_CHOICES"]]+[("9","Custom")],"0")
f=Backend("fan",[(r[0],r[1]) for r in m["FAN_CHOICES"]],"0")
c=Backend("charge",[("0","No Limit"),("55","Always_Docked"),("85","High_Charge")],"0")
def call(args):
    if args[0]=="pkexec":
        events.append(args);return 0
    assert args[0]==m["HELPER"]
    op=int(args[1])
    if op in (1,3,4,8,9):
        return state[{1:"color",3:"color_support",4:"auto",8:"chg_support",9:"charge"}[op]]
    assert op in (2,5)
    events.append(args)
    state[{2:"color",5:"auto"}[op]]=int(args[2])
    return 0
def create(app,*args):
    cls=m["TrayController"]
    ctl=cls(app,p,f,c,"tr",run=call,launch=lambda a:events.append(a),config_check=lambda _:True,warning=lambda *a:warnings.append(a))
    assert not events,events
    assert ctl.ptray.toolTip()=="Güç ve Fan" and ctl.stray.toolTip()=="Switch Ayarları"
    assert [x.text() for x in ctl.power.values()]==["Performans","Dengeli","Verimlilik"]
    assert [x.text() for x in ctl.fan.values()]==["Normal","Serin","Sessiz"]
    assert ctl.power["0"].isChecked() and ctl.fan["0"].isChecked()
    assert ctl.chg["55"].text()=="60%: Sürekli dock kullanımı"
    assert ctl.color[3].isChecked()
    ctl.power["5"].trigger();assert events[-1]==("power","5",["pkexec"])
    assert ctl.power["5"].isChecked() and ctl.fan["0"].isChecked()
    ctl.fan["2"].trigger();assert events[-1]==("fan","2",["pkexec"])
    ctl.auto.trigger();assert events[-1]==[m["HELPER"],"5","1"]
    ctl.chg["55"].trigger();assert events[-1]==("charge","55",["pkexec"]);assert warnings
    ctl.color[5].trigger();assert events[-1]==[m["HELPER"],"2","7"];assert ctl.color[5].isChecked()
    n=len(events);ctl.color[5].trigger();assert n==len(events)
    ctl.color[1].trigger();assert events[-1]==[m["HELPER"],"2","1"]
    ctl.stats.trigger();assert events[-1]==["x-terminal-emulator","-e","pkexec","tegrastats-l4t"]
    ctl.reboot.trigger();assert events[-1]==["pkexec","r2c"]
    m["TrayController"].help_action.__globals__["VENDOR"]=root/"verification"
    ctl.help.trigger();assert ctl.dialog is not None and ctl.dialog.isVisible();ctl.dialog.close()
    p.current="9";ctl.refresh();assert not any(a.isChecked() for a in ctl.power.values())
    ctl.config_check=lambda _:False;ctl.refresh();assert not ctl.power["0"].isEnabled()
    n=len(events);ctl.select_power("0");assert len(events)==n
    state.update(chg_support=0,color_support=0)
    ctl.refresh();assert not ctl.chgmenu.menuAction().isVisible() and not ctl.colmenu.menuAction().isVisible()
    n=len(events);ctl.select_charge("0");ctl.select_color(0);assert n==len(events)
    for palette_color in ("#232629","#eff0f1"):
        pal=app.palette();pal.setColor(QPalette.WindowText,QColor(palette_color));app.setPalette(pal)
        ctl.update_icons()
        for tray in (ctl.ptray,ctl.stray):
            pix=tray.icon().pixmap(22,22).toImage()
            assert any(pix.pixelColor(x,y).alpha()>0 for x in range(22) for y in range(22))
    en=cls(app,p,f,c,"en",run=call,launch=lambda a:events.append(a),config_check=lambda _:True,warning=lambda *a:warnings.append(a))
    assert en.ptray.toolTip()=="Power and Fan" and en.stray.toolTip()=="Switch Settings"
    assert [a.text() for a in en.power.values()]==["Performance","Balanced","Efficiency"]
    assert [a.text() for a in en.fan.values()]==["Normal","Cool","Quiet"]
    en.timer.stop()
    # Actual main entry point drives event loop, both tray objects and singleton lock.
    QTimer.singleShot(100,app.quit)
    print("PASS: native Qt two menus, exact icon, all six profiles, vendor action arguments, TR/EN, no startup writes, capability guards, Qt help window, palette and entry point.")
    return ctl
backend=types.SimpleNamespace(nvpmodel=lambda:p,nvfmodel=lambda:f,nvcmodel=lambda:c)
assert m["main"](backend_module=backend,controller_factory=create,role=sys.argv[1])==0
