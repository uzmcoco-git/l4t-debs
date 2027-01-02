import runpy, os, types, tempfile
from unittest.mock import patch
import sys
m=runpy.run_path(sys.argv[1])
for env, expected in [({"LANG":"tr_TR.UTF-8"},"Yönetici yetkisi alınamadı. Parolanızı kontrol edip yeniden deneyin."),({"LANG":"en_US.UTF-8"},"Administrator authorization could not be obtained. Check your password and try again."),({"LANG":"en_US.UTF-8","LANGUAGE":"tr:en"},"Yönetici yetkisi alınamadı. Parolanızı kontrol edip yeniden deneyin.")]:
    for command in ("list","execute-system"):
        with patch.dict(os.environ,env,clear=True),patch("subprocess.run",return_value=types.SimpleNamespace(returncode=127,stderr="Error executing command as another user: Not authorized",stdout="")):
            try:m["Backend"]().invoke(command)
            except RuntimeError as e:assert str(e)==expected
            else:raise AssertionError("unexpected success")
assert m["authorization_error"](126,"Error executing command as another user: Request dismissed",{"LANG":"tr_TR.UTF-8"})=="Yetkilendirme iptal edildi."
assert m["authorization_error"](126,"",{"LANG":"en_US.UTF-8"})=="Authorization was canceled."
assert m["authorization_error"](1,"R2C: Boot configuration changed; reopen menu",{"LANG":"en_US.UTF-8"})=="R2C: Boot configuration changed; reopen menu"
with patch("subprocess.run",return_value=types.SimpleNamespace(returncode=0,stderr="",stdout="ok")):assert m["Backend"]().invoke("list")=="ok"
print("PASS: R2C failed authorization, dismissal, TR/EN locale and unchanged success")
