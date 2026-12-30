#!/usr/bin/env python3
import contextlib
import importlib.machinery
import importlib.util
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import Mock, patch

loader = importlib.machinery.SourceFileLoader('r2c',str(Path(__file__).with_name('r2c')))
spec = importlib.util.spec_from_loader(loader.name,loader)
r = importlib.util.module_from_spec(spec)
sys.modules[spec.name] = r
loader.exec_module(r)


class ParseTests(unittest.TestCase):
    def test_actual_index_mapping(self):
        main=b'# comment\r\n[config]\r\nautoboot=0\r\n{Heading}\r\n[Ubuntu]\r\nicon=\r\n\r\n[Stock]\r\n'
        more=[('A.ini',b'[config]\n[Ubuntu test]\n[Missing icon]\n'),
              ('b.ini', b'{Caption}\n[Duplicate]\n')]
        rows,limit=r.parse_config(main,more,r.WORDS['tr'])
        self.assertEqual([(x.label,x.param1,x.param2) for x in rows],
                         [('Ubuntu',1,0),('Stock',2,0),('Ubuntu test',1,1),('Missing icon',2,1),('Duplicate',3,1)])
        self.assertFalse(limit)

    def test_preconfig_not_selectable_but_counted(self):
        rows,_=r.parse_config(b'[Before]\n[config]\n[After]\n',[],r.WORDS['en'])
        self.assertEqual([(x.label,x.param1) for x in rows],[('After',2)])

    def test_limit_mariko_index(self):
        main=b'[config]\n'+b''.join(f'[entry {i}]\n'.encode() for i in range(1,21))
        rows,limit=r.parse_config(main,[],r.WORDS['en'])
        self.assertTrue(limit); self.assertEqual(len(rows),15)
        self.assertEqual(rows[-1].param1,15)

    def test_missing_config_duplicate_malformed_rejected(self):
        for data in (b'[test]\n',b'[config]\n[config]\n',b'[config]\n[x\n',
                     b'[config]\n[\x00]\n',b'[config]\n'+b'x'*511):
            with self.subTest(data=data[:25]), self.assertRaises(ValueError):
                r.parse_config(data,[],r.WORDS['tr'])

    def test_control_text_sanitized(self):
        self.assertEqual(r.clean_label(b'--option\x0c<foo>'),'--option�<foo>')
        self.assertNotIn('\n',r.clean_label(b'a\nb'))

    def test_ascii_order_skip_hidden_and_case_insensitive_extension(self):
        with tempfile.TemporaryDirectory() as d:
            p=Path(d)/'bootloader'; (p/'ini').mkdir(parents=True)
            (p/'hekate_ipl.ini').write_bytes(b'[config]\n[Stock]\n')
            for name in ['z.INI','A.ini','b.ini','.hidden.ini','hidden.ini','not.txt']:
                (p/'ini'/name).write_bytes(b'['+name.encode()+b']\n')
            def mock_reader(path,fat_attr=False):
                if path.name=='hidden.ini':return None
                return r.read_regular(path)
            main,more,snap=r.load_configs(Path(d),reader=mock_reader)
            self.assertEqual([n for n,_ in more],['A.ini','b.ini','z.INI'])
            (p/'ini'/'b.ini').write_bytes(b'[changed]\n')
            self.assertNotEqual(snap,r.load_configs(Path(d),reader=mock_reader)[2])

    def test_symlink_rejected(self):
        with tempfile.TemporaryDirectory() as d:
            p=Path(d)/'bootloader'; p.mkdir()
            dest=Path(d)/'target';dest.write_text('[config]')
            (p/'hekate_ipl.ini').symlink_to(dest)
            with self.assertRaises(OSError):r.load_configs(Path(d))

    def test_boot_device_from_cmdline(self):
        with tempfile.TemporaryDirectory() as d:
            root=Path(d)
            (root/'mmcblk0').touch()
            (root/'mmcblk0p1').touch()
            # Actual Switch cmdline: boot_m=1 selected, but Linux only has mmcblk0.
            self.assertEqual(r.boot_device('quiet boot_m=1 boot_p=1',root),root/'mmcblk0p1')
            self.assertEqual(r.boot_device('quiet boot_m=1 boot_p=2',root),root/'mmcblk0p2')
            self.assertEqual(r.boot_device('quiet',root),root/'mmcblk0p1')
            (root/'mmcblk1').touch() # Actual disk present but partition absent: no fallback.
            self.assertEqual(r.boot_device('quiet boot_m=1 boot_p=1',root),root/'mmcblk1p1')
            self.assertFalse((root/'mmcblk1p1').exists())
            (root/'mmcblk1p1').touch()
            self.assertEqual(r.boot_device('quiet boot_m=1 boot_p=1',root),root/'mmcblk1p1')
            for value in ('boot_m=2','boot_p=0','boot_p=x','boot_m=1 boot_m=0','boot_p=999'):
                with self.subTest(value=value), self.assertRaises(ValueError):r.boot_device(value,root)

    def test_boot_disk_symlink_never_falls_back(self):
        with tempfile.TemporaryDirectory() as d:
            root=Path(d)
            (root/'mmcblk1').symlink_to(root/'missing-disk')
            self.assertEqual(r.boot_device('boot_m=1 boot_p=1',root),root/'mmcblk1p1')

    def test_diagnostic_excludes_file_paths(self):
        exc=FileNotFoundError(2,'No such file or directory','/private/config.ini')
        self.assertIn('errno 2',r.diagnostic(exc))
        self.assertNotIn('/private',r.diagnostic(exc))
        self.assertIn('exit status: 32',r.diagnostic(subprocess.CalledProcessError(32,['mount','/private'])))

    def test_locale(self):
        missing=Path('/nonexistent-r2c-locale')
        self.assertEqual(r.language({'LANG':'tr_TR.UTF-8'},missing),'tr')
        self.assertEqual(r.language({'LANG':'en_US.UTF-8'},missing),'en')
        self.assertEqual(r.language({'LANGUAGE':'tr:en','LANG':'en_US.UTF-8'},missing),'tr')
        self.assertEqual(r.language({},missing),'en')
        with tempfile.TemporaryDirectory() as d:
            f=Path(d)/'locale';f.write_text('LANG=tr_TR.UTF-8\n')
            self.assertEqual(r.language({'LANG':'C.UTF-8'},f),'tr')


class FlowTests(unittest.TestCase):
    def fake_ui(self, selections, approvals):
        ui=Mock();ui.t=r.WORDS['tr'];ui.select.side_effect=selections;ui.confirm.side_effect=approvals
        return ui

    def test_close_and_cancel_never_dispatch(self):
        ui=self.fake_ui([None],[])
        self.assertIsNone(r.choose(ui,[]))
        item=r.Target('Ubuntu','self',1,0,'Başlat')
        ui=self.fake_ui([item,None],[False])
        self.assertIsNone(r.choose(ui,[item]))

    def test_ums_separate_submenu(self):
        t=r.WORDS['tr'];sub=r.menu_targets([],t)[-1]
        item=r.Target('eMMC GPP','ums',3,0,t['ums'])
        ui=self.fake_ui([sub,item],[True])
        self.assertEqual(r.choose(ui,[]),item)
        second=ui.select.call_args_list[1].args[0]
        self.assertEqual([(x.action,x.param1) for x in second],[('ums',i) for i in range(7)])
        ui.confirm.assert_called_once_with(item)
        self.assertEqual([x.icon for x in second],['media-flash-sd-mmc']+['drive-harddisk']*3+['drive-removable-media']*3)

    def test_system_icons_ignore_custom_sd_paths(self):
        rows,_=r.parse_config(b'[config]\n[Ubuntu]\nicon=../../evil.svg\n',[('x.ini',b'[Other]\nicon=evil.png\n')],r.WORDS['en'])
        self.assertEqual([x.icon for x in rows],['system-run','system-run'])
        self.assertEqual([x.icon for x in r.menu_targets(rows,r.WORDS['en'])],['system-run','system-run','preferences-system-startup','system-reboot','drive-removable-media-usb'])

    def test_yad_inert_input_and_bad_tokens(self):
        with tempfile.TemporaryDirectory() as d:
            ui=r.UI('tr',Path(d));item=r.Target('--action=<x>','self',1,0,'Başlat')
            result=Mock(returncode=0,stdout='0\n')
            with patch.object(ui,'run',return_value=result) as run:
                self.assertEqual(ui.select([item],'select','exit'),item)
                options,data=run.call_args.args
                self.assertFalse(any('action=<x>' in arg for arg in options))
                self.assertIn('--action=<x>\n',data)
            for rc,out in [(252,'0'),(1,'0'),(0,'1'),(0,'0|'),(0,'')]:
                with patch.object(ui,'run',return_value=Mock(returncode=rc,stdout=out)):
                    self.assertIsNone(ui.select([item],'select','exit'))

    def test_ums_confirm_warns(self):
        with tempfile.TemporaryDirectory() as d:
            ui=r.UI('tr',Path(d));item=r.Target('eMMC','ums',1,0,'UMS')
            with patch.object(ui,'run',return_value=Mock(returncode=1)) as run:
                self.assertFalse(ui.confirm(item))
                self.assertIn(ui.t['ums_warning'], ' '.join(run.call_args.args[0]))
            for rc,expected in [(0,False),(1,False),(252,False),(10,True)]:
                with patch.object(ui,'run',return_value=Mock(returncode=rc)):
                    self.assertEqual(ui.confirm(item),expected)

    def test_start_use_mock_mount_and_dispatch_only_after_release(self):
        with tempfile.TemporaryDirectory() as d:
            version=Path(d)/'version';version.write_text('5.1.2')
            events=[]
            @contextlib.contextmanager
            def volume(_):
                events.append('mount')
                try:yield Path(d)
                finally:events.append('unmount')
            data=(b'[config]\n[Ubuntu]\n',[],b'snapshot')
            item=r.Target('Ubuntu','self',1,0,'Başlat')
            ui=self.fake_ui([item],[True])
            self.assertEqual(r.start(ui,volume=volume,load=lambda _:data,
                dispatch=lambda _:events.append('reboot'),get_device=lambda:Path('/mock'),
                version_file=version),0)
            self.assertEqual(events,['mount','unmount','reboot'])
            ui=self.fake_ui([item],[True]);events.clear()
            load=Mock(side_effect=[data,(data[0],[],b'changed')])
            self.assertEqual(r.start(ui,volume=volume,load=load,dispatch=lambda _:events.append('reboot'),
                get_device=lambda:Path('/mock'),version_file=version),1)
            self.assertEqual(events,['mount','unmount'])

    def test_dispatch_limits(self):
        for action,p1,p2 in [('self',0,0),('self',16,1),('self',1,2),('ums',7,0),
                             ('normal',1,0),('submenu',0,0)]:
            with self.assertRaises(ValueError):r.validated_action(r.Target('x',action,p1,p2,'x'))
        for action,p1,p2 in [('self',1,0),('self',15,1),('ums',0,0),('ums',6,0),
                             ('normal',0,0),('bootloader',0,0)]:
            r.validated_action(r.Target('x',action,p1,p2,'x'))

    def test_dispatch_mock_calls_and_reset(self):
        class FakePath:
            def __truediv__(self,name):return self
            def lstat(self):return Mock(st_uid=0,st_mode=0o100644)
            def exists(self):return True
        root=FakePath();item=r.Target('test','self',2,1,'Launch')
        write=Mock();run=Mock()
        r.execute_target(item,root,write,run)
        self.assertEqual([call.args[1:] for call in write.call_args_list],
                         [('action','normal'),('entry_id',''),('param1',2),('param2',1),('action','self')])
        run.assert_called_once()
        write.reset_mock();run.side_effect=subprocess.CalledProcessError(1,'mock')
        with self.assertRaises(subprocess.CalledProcessError):r.execute_target(item,root,write,run)
        self.assertEqual(write.call_args.args[1:],('action','normal'))

    def test_mountinfo_unique_identity(self):
        p=Path('/run/r2c-boot-test')
        line='19 1 179:1 / /run/r2c-boot-test ro,nosuid,nodev,noexec - vfat /dev/mmcblk0p1 rw\n'
        self.assertEqual(r.mount_record(p,lambda:line),('19','179:1',['ro','nosuid','nodev','noexec'],'vfat'))
        self.assertIsNone(r.mount_record(p,lambda:''))
        with self.assertRaises(ValueError):r.mount_record(p,lambda:line*2)

if __name__=='__main__':unittest.main(verbosity=2)

