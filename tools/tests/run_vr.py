# python -I run_vr.py <pylibs> <vr harness dir> <addon dir>
import sys, os
sys.path.insert(0, sys.argv[1])
from lupa import lua51
H, ADDON = sys.argv[2], sys.argv[3]
L = lua51.LuaRuntime(unpack_returned_tuples=True)
src = open(os.path.join(H, "wowmock.lua"), encoding="utf-8").read() + "\n" + open(os.path.join(H, "mock_vr.lua"), encoding="utf-8").read()
L.execute(src)
fails = []
def check(c, m):
    print(("  PASS " if c else "  FAIL ") + m)
    if not c: fails.append(m)
L.globals().check = check
L.execute("NS = {}")
files = [l.strip() for l in open(os.path.join(ADDON, "VendorRecipes.toc"), encoding="utf-8") if l.strip() and not l.startswith("#") and not l.lower().startswith("libs")]
try:
    for f in files:
        s = open(os.path.join(ADDON, f), encoding="utf-8").read()
        fn = L.eval("function(src, name) local f, err = loadstring(src, name); if not f then error(err) end; return f end")(s, f)
        L.eval("function(f) f('VendorRecipes', NS) end")(fn)
    L.execute(open(os.path.join(H, "scenario.lua"), encoding="utf-8").read())
except Exception as e:
    fails.append("error " + str(e)); print("  ERROR", e)
for p in L.eval("M.printed").values(): print("    chat: " + p)
print("\n%d failure(s)" % len(fails))
