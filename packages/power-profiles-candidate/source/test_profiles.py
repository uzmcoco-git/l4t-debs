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
    def test_standalone_settings_launcher_requires_both_files(self):
        with tempfile.TemporaryDirectory() as directory:
            path=pathlib.Path(directory)
            exe=path/"switch-settings-qt"
            desktop=path/"switch-settings-qt.desktop"
            check=lambda: M["standalone_settings_installed"](exe,desktop)
            self.assertFalse(check())
            exe.write_text("#!/bin/sh\n")
            exe.chmod(0o755)
            self.assertFalse(check())
            desktop.write_text("[Desktop Entry]\nExec=/usr/bin/switch-settings-qt\n")
            self.assertTrue(check())
            exe.chmod(0o644)
            self.assertFalse(check())
            exe.chmod(0o755)
            desktop.unlink()
            self.assertFalse(check())

    def test_guard_skips_only_legacy_indicator_registration(self):
        source=(ROOT.parent/"verification"/"vendor-indicator.py").read_bytes()
        for language in ("en","tr"):
            tree=ast.parse(source)
            if language=="tr":
                tree=M["Translate"]().visit(tree)
            before_functions={n.name:ast.dump(n) for n in tree.body if isinstance(n,ast.FunctionDef)}
            self.assertTrue(M["guard_legacy_settings"](tree))
            self.assertEqual(before_functions,{n.name:ast.dump(n) for n in tree.body if isinstance(n,ast.FunctionDef)})
            guards=[n for n in tree.body if isinstance(n,ast.If) and ast.unparse(n.test)=="_switch_show_legacy_settings"]
            self.assertEqual(len(guards),5)
            power=[n for n in tree.body if ast.unparse(n).startswith("indicator = appindicator.Indicator.new(")]
            self.assertEqual(len(power),1)
            # Execute only the exact five guarded startup statements and the
            # stock power-indicator constructor. No vendor import/hardware calls.
            subset=[n for n in tree.body if n in guards or n in power]
            program=compile(ast.fix_missing_locations(ast.Module(body=subset,type_ignores=[])),"tray-guard","exec")
            for show_legacy in (False,True):
                calls=[]
                def new(identifier,icon,category):
                    calls.append(("new",identifier,icon,category))
                    return types.SimpleNamespace(
                        set_status=lambda value:calls.append(("status",identifier,value)),
                        set_menu=lambda value:calls.append(("menu",identifier,value)))
                def build_app_menu():
                    calls.append(("build_app_menu",))
                    return types.SimpleNamespace(get_children=lambda: [])
                env=dict(_switch_show_legacy_settings=show_legacy,
                         appindicator=types.SimpleNamespace(
                             Indicator=types.SimpleNamespace(new=new),
                             IndicatorCategory=types.SimpleNamespace(SYSTEM_SERVICES="system"),
                             IndicatorStatus=types.SimpleNamespace(ACTIVE="active")),
                         INDICATOR_ID="nvpmodel",INDICATORAPPS_ID="nvpmodel_apps",
                         ICON_SHADOW="power",ICON_DEFAULT="settings",
                         build_app_menu=build_app_menu)
                exec(program,env)
                ids=[call[1] for call in calls if call[0]=="new"]
                self.assertEqual(ids,["nvpmodel_apps","nvpmodel"] if show_legacy else ["nvpmodel"])
                self.assertEqual(any(call[0]=="build_app_menu" for call in calls),show_legacy)
                self.assertEqual("indicatorApps" in env,show_legacy)
                self.assertIn("indicator",env)

    def test_guard_rejects_incomplete_vendor_structure(self):
        source=(ROOT.parent/"verification"/"vendor-indicator.py").read_bytes()
        tree=ast.parse(source)
        tree.body=[node for node in tree.body if ast.unparse(node)!="main_app_menu = build_app_menu()"]
        before=ast.dump(tree)
        self.assertFalse(M["guard_legacy_settings"](tree))
        self.assertEqual(ast.dump(tree),before)
if __name__=="__main__":
    unittest.main(verbosity=2)
