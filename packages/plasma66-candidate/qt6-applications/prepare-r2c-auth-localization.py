#!/usr/bin/python3
"""Localize R2C authorization failures; do not change the privileged helper."""
from pathlib import Path
import sys
p=Path(sys.argv[1]);s=p.read_text()
anchor='HELPER="/usr/libexec/switch-r2c-helper"\n'
add='''HELPER="/usr/libexec/switch-r2c-helper"

def authorization_language(env=None):
    env = os.environ if env is None else env
    effective = next((env.get(k) for k in ("LC_ALL", "LC_MESSAGES", "LANG") if env.get(k)), "")
    def lang(value):
        return value.split(".", 1)[0].split("@", 1)[0].replace("-", "_").split("_", 1)[0].lower()
    if lang(effective) in ("c", "posix"):
        return "en"
    preferred = next((v for v in env.get("LANGUAGE", "").split(":") if v), effective)
    return "tr" if lang(preferred) == "tr" else "en"

def authorization_error(code, stderr, env=None):
    # pkexec(1): 126 = dismissed authentication dialog; 127 =
    # authorization/authentication could not be obtained or an execution error.
    # Do not claim a specific wrong password from 127 alone.
    tr = authorization_language(env) == "tr"
    if code == 126:
        return "Yetkilendirme iptal edildi." if tr else "Authorization was canceled."
    if code == 127 or (stderr or "").strip() == "Administrator authorization required":
        return ("Yönetici yetkisi alınamadı. Parolanızı kontrol edip yeniden deneyin."
                if tr else "Administrator authorization could not be obtained. Check your password and try again.")
    return (stderr or ("Yönetici işlemi tamamlanmadı." if tr else "The administrator operation could not be completed.")).strip()[:400]
'''
assert s.count(anchor)==1;s=s.replace(anchor,add)
old='raise RuntimeError((result.stderr or "Yönetici işlemi tamamlanmadı.").strip()[:400])'
assert s.count(old)==1;s=s.replace(old,'raise RuntimeError(authorization_error(result.returncode, result.stderr))')
compile(s,str(p),"exec");p.write_text(s)
