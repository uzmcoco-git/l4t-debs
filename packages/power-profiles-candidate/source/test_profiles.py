#!/usr/bin/env python3
"""Pure mocked GTK/backend tests; never access actual clocks or devices."""
import ast, hashlib, pathlib, runpy, tempfile, types, unittest
ROOT=pathlib.Path(__file__).resolve().parent
M=runpy.run_path(str(ROOT/"switch-bsp-indicator"))
class MenuItem:
    def __init__(self,label=""):
        self.label=label; self.sensitive=True; self.active=False; self.callbacks=[]; self.radio=False
    @classmethod
    def new_with_label(cls,label): return cls(label)
    def set_sensitive(self,v): self.sensitive=v
    def set_draw_as_radio(self,v): self.radio=v
    def connect(self,signal,callback,*args): self.callbacks.append((callback,args))
    def get_active(self): return self.active
    def set_active(self,v):
        # Model GTK activation/toggle emission when programmatically set.
        if bool(v)!=self.active:
            self.active=bool(v)
            for cb,args in self.callbacks: cb(self,*args)
    def click(self):
        if self.sensitive: self.set_active(not self.active)
class Menu:
    def __init__(self): self.items=[]
    def append(self,item): self.items.append(item)
    def show_all(self): pass
class Dialog:
    seen=[]
    def __init__(self,*args): self.seen.append(args[-1])
    def set_title(self,*args): pass
    def run(self): return 0
    def destroy(self): pass
class Backend:
    def __init__(self, modes, active):
        self.modes=[types.SimpleNamespace(id=i,name=n) for i,n in modes.items()]
        self.current=active; self.calls=[]; self.success=True; self.error=False
    def power_modes(self): return self.modes
    def fan_modes(self): return self.modes
    def cur_mode(self):
        if self.error: raise ValueError("simulated invalid current status")
        return self.current
    def set_mode(self,mode,cmd,force=False):
        self.calls.append((mode,tuple(cmd),force))
        if self.success: self.current=mode
        return self.success
class Helper:
    def __init__(self,auto): self.auto=auto; self.writes=[]
    def call(self,cmd):
        if cmd[1]=="4": return self.auto
        self.writes.append(cmd)
        self.auto=int(cmd[-1])
        return 0
class Indicator:
    def __init__(self): self.label=None
    def set_label(self,label,_): self.label=label.strip()
def fixture(language="tr", pcur="0", fcur="0", auto=0,supported=True):
    modes={"0":"Console","1":"Handheld","2":"OC_CPU","3":"OC_GPU","4":"OC_All","5":"Perf_All","6":"Perf_OC_All"}
    pm=Backend(modes,pcur)
    fm=Backend({"0":"Console","1":"Handheld","2":"Cool"},fcur)
    helper=Helper(auto); indicator=Indicator()
    gtk=types.SimpleNamespace(Menu=Menu,MenuItem=MenuItem,CheckMenuItem=MenuItem,
        SeparatorMenuItem=MenuItem,MessageDialog=Dialog,
        MessageType=types.SimpleNamespace(WARNING=1),ButtonsType=types.SimpleNamespace(OK=1))
    env=dict(gtk=gtk,pm=pm,fm=fm,indicator=indicator,INDICATOR_ID="power",
             subprocess=helper,nvpmodel_helper_path="/test/mock",
             GET_AUTO_PROFILES="4",SET_AUTO_PROFILES="5")
    controller=M["ProfileMenu"](env,language,config_check=lambda _: supported)
    menu=controller.build()
    return pm,fm,helper,indicator,controller,menu
class TestProfiles(unittest.TestCase):
    def test_turkish_mapping(self):
        pm,fm,h,i,c,m=fixture()
        self.assertEqual([x.label for x in c.power.values()],["Performans","Dengeli","Verimlilik"])
        self.assertEqual([x.label for x in c.fan.values()],["Normal","Serin","Sessiz"])
        self.assertEqual(list(c.power),["5","0","1"])
        self.assertEqual(list(c.fan),["0","2","1"])
        self.assertEqual(i.label,"Dengeli")
    def test_english_mapping(self):
        *_,c,m=fixture("en")
        self.assertEqual([x.label for x in c.power.values()],["Performance","Balanced","Efficiency"])
        self.assertEqual([x.label for x in c.fan.values()],["Normal","Cool","Quiet"])
    def test_power_independent(self):
        pm,fm,h,i,c,m=fixture(fcur="1")
        c.power["5"].click()
        self.assertEqual(pm.calls,[("5",("pkexec",),False)])
        self.assertFalse(fm.calls); self.assertFalse(h.writes)
        self.assertTrue(c.fan["1"].active); self.assertEqual(i.label,"Performans")
    def test_fan_independent(self):
        pm,fm,h,i,c,m=fixture(pcur="1")
        c.fan["2"].click()
        self.assertFalse(pm.calls); self.assertEqual(fm.calls,[("2",("pkexec",),False)])
        self.assertTrue(c.power["1"].active); self.assertEqual(i.label,"Verimlilik")
    def test_no_oc_offered(self):
        *_,c,m=fixture()
        self.assertEqual(set(c.power),{"5","0","1"})
        self.assertTrue(all(item.radio for item in c.power.values()))
    def test_custom_start_is_untouched(self):
        pm,fm,h,i,c,m=fixture(pcur="6",auto=1)
        self.assertEqual(i.label,"Özel");self.assertFalse(any(x.active for x in c.power.values()))
        self.assertEqual(pm.calls+fm.calls+h.writes,[])
        self.assertTrue(c.auto_item.active)
        c.power["0"].click()
        self.assertEqual(pm.calls,[("0",("pkexec",),False)])
    def test_unknown_status_disables_affected(self):
        pm,fm,h,i,c,m=fixture(pcur=None)
        self.assertTrue(all(not x.sensitive for x in c.power.values()))
        self.assertTrue(c.fan["2"].sensitive)
        c.power["1"].click();self.assertFalse(pm.calls)
    def test_read_error_does_not_apply(self):
        pm,fm,h,i,c,m=fixture()
        pm.error=True;c.refresh();c.power["1"].click()
        self.assertFalse(pm.calls)
    def test_unsupported_configuration(self):
        pm,fm,h,i,c,m=fixture(supported=False)
        self.assertTrue(all(not x.sensitive for x in (*c.power.values(),*c.fan.values())))
        c.power["5"].click();c.fan["2"].click()
        self.assertFalse(pm.calls+fm.calls)
    def test_failed_authorization_no_force_or_fan_change(self):
        pm,fm,h,i,c,m=fixture(pcur="0",fcur="1")
        pm.success=False;c.power["5"].click()
        self.assertEqual(pm.calls,[("5",("pkexec",),False)])
        self.assertEqual(i.label,"Dengeli");self.assertFalse(fm.calls)
    def test_monitor_is_read_only(self):
        pm,fm,h,i,c,m=fixture()
        pm.current="5";fm.current="2";h.auto=1;c.refresh()
        self.assertEqual(pm.calls+fm.calls+h.writes,[])
        self.assertTrue(c.power["5"].active and c.fan["2"].active and c.auto_item.active)
    def test_automatic_only_explicit(self):
        pm,fm,h,i,c,m=fixture(auto=1)
        self.assertFalse(h.writes);c.auto_item.click()
        self.assertEqual(h.writes,[["/test/mock","5","0"]])
        self.assertFalse(pm.calls+fm.calls)
    def test_reselect_current_does_not_reapply(self):
        pm,fm,h,i,c,m=fixture()
        c.power["0"].click();c.fan["0"].click();self.assertFalse(pm.calls+fm.calls)
        self.assertTrue(c.power["0"].active and c.fan["0"].active)
    def test_real_configs(self):
        for f in (ROOT.parent/"verification"/"t210.conf",ROOT.parent/"verification"/"t210b01.conf"):
            with self.subTest(f=f.name):
                data=f.read_text()
                b=types.SimpleNamespace(raw_conf=data.splitlines(),conf_path=str(f))
                self.assertTrue(M["_verified_config"](b))
                with tempfile.TemporaryDirectory() as t:
                    p=pathlib.Path(t)/"custom.conf"
                    p.write_text(data.replace("CPU_OVERCLOCK CPU_OC_CNTL 0","CPU_OVERCLOCK CPU_OC_CNTL 1",1))
                    b.conf_path=str(p);self.assertFalse(M["_verified_config"](b))
                    b.raw_conf=p.read_text().splitlines();self.assertFalse(M["_verified_config"](b))
    def test_pinned_vendor_ast_and_unknown_Fallback(self):
        src=(ROOT.parent/"verification"/"vendor-indicator.py").read_bytes()
        for lang in ("en","tr"):
            self.assertIsNotNone(M["simplified_code"](src,"vendor",lang))
        self.assertIsNone(M["simplified_code"](src+b"# changed\n","vendor","tr"))
    def test_locale(self):
        self.assertEqual(M["session_language"]({"LANG":"tr_TR.UTF-8"}),"tr")
        self.assertEqual(M["session_language"]({"LANG":"en_US.UTF-8"}),"en")
        self.assertEqual(M["session_language"]({"LC_ALL":"C","LANGUAGE":"tr"}),"en")
    def test_legacy_settings_ast_is_exact_and_unconditional(self):
        # Compare all top-level AST statements to the previously shipped
        # translated vendor program. Only the five power/fan statements
        # may differ; legacy menu, settings operations and registration
        # must remain byte-for-byte equivalent as ASTs.
        source=(ROOT.parent/"verification"/"vendor-indicator.py").read_bytes()
        for language in ("en","tr"):
            with self.subTest(language=language):
                original=ast.parse(source)
                if language=="tr":
                    original=M["Translate"]().visit(original)
                captured=[]
                func=M["simplified_code"]
                glob=func.__globals__
                builtin_compile=compile
                def capture(tree,filename,mode,*args,**kwargs):
                    captured.append(tree)
                    return builtin_compile(tree,filename,mode,*args,**kwargs)
                assert "compile" not in glob
                glob["compile"]=capture
                try:
                    self.assertIsNotNone(func(source,"vendor",language))
                finally:
                    del glob["compile"]
                self.assertEqual(len(captured),1)
                candidate=captured[0]
                self.assertEqual(len(original.body),len(candidate.body))
                changed=[]
                for old,new in zip(original.body,candidate.body):
                    if ast.dump(old)==ast.dump(new):
                        continue
                    if isinstance(old,ast.FunctionDef) and old.name=="build_menu":
                        self.assertEqual(ast.unparse(new.body[0]),"return _switch_build_menu()")
                        changed.append("build")
                    elif isinstance(old,ast.For) and ast.unparse(old.iter)=="main_menu.get_children()":
                        self.assertEqual(ast.unparse(new),"_switch_refresh()")
                        changed.append("initial")
                    elif isinstance(old,ast.Expr) and ast.unparse(old.value)=="threading.Thread(target=mode_change_monitor, args=[running]).start()":
                        self.assertEqual(ast.unparse(new),"_switch_start_monitor()")
                        changed.append("monitor")
                    elif isinstance(old,ast.Assign) and len(old.targets)==1 and isinstance(old.targets[0],ast.Name) and old.targets[0].id in ("pwr_mode","fan_mode"):
                        changed.append(old.targets[0].id)
                    else:
                        self.fail("Unexpected AST difference: "+ast.unparse(old))
                self.assertCountEqual(changed,["build","initial","monitor","pwr_mode","fan_mode"])
                self.assertIn("indicatorApps = appindicator.Indicator.new",ast.unparse(candidate))
                self.assertIn("indicatorApps.set_menu(main_app_menu)",ast.unparse(candidate))
                self.assertNotIn("_switch_show_legacy_settings",ast.unparse(candidate))
        self.assertNotIn("guard_legacy_settings",M)
        self.assertNotIn("standalone_settings_installed",M)
if __name__=="__main__":
    unittest.main(verbosity=2)
