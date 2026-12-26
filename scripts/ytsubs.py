#!/usr/bin/env python3
import html,json,os,re,sys,glob,shutil,subprocess,time,urllib.request as U
import xml.etree.ElementTree as ET
from concurrent.futures import ThreadPoolExecutor,as_completed
H=os.path.expanduser("~"); F=os.path.join(os.environ.get("XDG_CONFIG_HOME",H+"/.config"),"victoria-shell/yt-subs.json")
CID=r"UC[\w-]{22}"
A=os.path.join(os.environ.get("XDG_CACHE_HOME",H+"/.cache"),"victoria-shell/yt-avatars")
def get(u): return U.urlopen(U.Request(u,headers={"User-Agent":"Mozilla/5.0","Cookie":"SOCS=CAI"}),timeout=15).read().decode("utf-8","replace")
def resolve(l):
    m=re.search(CID,l)
    if m: return m[0]
    l=l.strip()
    if l.startswith("@"): l="https://www.youtube.com/"+l
    if not re.match(r"https?://([\w-]+\.)?(youtube\.com|youtu\.be)/",l): raise ValueError("not a YouTube link")
    t=get(l)
    m=re.search(r'"externalId":"(%s)"'%CID,t) or re.search(r'channel_id=(%s)'%CID,t) or re.search(r'"channelId":"(%s)"'%CID,t)
    if not m: raise ValueError("channel not found")
    return m[1]
def from_file(p):
    t=open(p,encoding="utf-8",errors="replace").read(); out={}
    for line in t.splitlines():          # FreeTube .db: one JSON object per line
        try:
            for s in json.loads(line).get("subscriptions",[]): out[s["id"]]=s.get("name") or s["id"]
        except (ValueError,AttributeError,KeyError,TypeError): pass
    if not out:                          # OPML, CSV, JSON, list of links
        names={c:n for n,c in re.findall(r'title="([^"]*)"[^>]*channel_id=(%s)'%CID,t)}
        for c in re.findall(CID,t): out[c]=names.get(c,c)
        for l in t.split():
            if "youtube.com/@" in l or l.startswith("@"):
                try: c=resolve(l); out.setdefault(c,c)
                except Exception: pass
    return out
def feed(c):
    ns={"a":"http://www.w3.org/2005/Atom","y":"http://www.youtube.com/xml/schemas/2015"}
    try:
        r=ET.fromstring(get("https://www.youtube.com/feeds/videos.xml?channel_id="+c))
        return r.findtext("a:title","",ns),[{"short":any("/shorts/" in k.get("href","") for k in e.findall("a:link",ns)),"id":e.findtext("y:videoId","",ns),"title":e.findtext("a:title","",ns),
          "cid":c,"author":r.findtext("a:title","",ns),"date":e.findtext("a:published","",ns)[:10]} for e in r.findall("a:entry",ns)]
    except Exception: return "",[]
def avatar(c):                              # profile picture, cached 30 days; a failure is retried after 1 h
    p=os.path.join(A,c+".jpg"); bad=p+".fail"
    age=lambda f: time.time()-os.path.getmtime(f) if os.path.exists(f) else 1e12
    if age(p)>30*86400 and age(bad)>3600:
        try:
            m=re.search(r'<meta property="og:image" content="([^"]+)"',get("https://www.youtube.com/channel/"+c))
            u=re.sub(r"=s\d+","=s88",html.unescape(m[1]))
            if not u.startswith("https://"): raise ValueError("bad address")
            data=U.urlopen(U.Request(u,headers={"User-Agent":"Mozilla/5.0"}),timeout=15).read()
            with open(p+".part","wb") as o: o.write(data)
            os.replace(p+".part",p)
        except Exception: open(bad,"w").close()
    return c,p if os.path.exists(p) else ""
def avatars(ch):                            # prints "<channel id> TAB <file>" as each one is ready
    os.makedirs(A,mode=0o700,exist_ok=True)
    with ThreadPoolExecutor(6) as x:
        for f in as_completed([x.submit(avatar,c) for c in ch if re.fullmatch(CID,c)]):
            c,p=f.result()
            if p: print(c+"\t"+p,flush=True)
def players():
    out=[]
    def add(i,n,cmd): out.append({"id":i,"name":n,"cmd":cmd})
    for b in ("celluloid","mpv","clapper"):
        if shutil.which(b): add(b,b.title(),[b])
    if shutil.which("flatpak"):
        have=subprocess.run(["flatpak","list","--app","--columns=application"],capture_output=True,text=True).stdout.split()
        for n,i in (("Celluloid","io.github.celluloid_player.Celluloid"),("Mpv","io.mpv.Mpv"),("Clapper","com.github.rafostar.Clapper")):
            if i in have: add(n.lower()+"-flatpak",n+" (Flatpak)",["flatpak","run",i])
    # AppImages: with or without ".AppImage" in the name, also one folder down (Applications/Clapper/...)
    for d in (H+"/applications",H+"/Applications"):
        for p in sorted(glob.glob(d+"/*")+glob.glob(d+"/*/*")):
            m=re.search("celluloid|clapper|mpv",os.path.relpath(p,d),re.I)
            if not (m and os.path.isfile(p) and os.access(p,os.X_OK)): continue
            if not p.lower().endswith(".appimage"):
                with open(p,"rb") as f: head=f.read(11)
                if head[8:10]!=b"AI": continue     # AppImage signature
            i=m[0].lower()+"-appimage"
            if all(o["id"]!=i for o in out): add(i,m[0].title()+" (AppImage)",[p])
    return out
def main():
    a=sys.argv[1:] or ["list"]
    if a[0]=="players": return print(json.dumps({"players":players()}))
    try: ch=json.load(open(F))
    except (OSError,ValueError): ch={}
    if a[0]=="avatars": return avatars(ch)
    msg=""
    try:
        if a[0]=="add": c=resolve(a[1]); ch[c]=feed(c)[0] or c; msg="Added "+ch[c]
        if a[0]=="import": new=from_file(os.path.expanduser(a[1].replace("file://",""))); ch.update(new); msg="Imported %d channels"%len(new)
        if a[0]=="remove": ch.pop(a[1],None)
        if a[0]=="clear": ch={}
    except Exception as e: msg="Error: %s"%e
    if a[0] in("add","import","remove","clear"):
        os.makedirs(os.path.dirname(F),exist_ok=True); json.dump(ch,open(F+".tmp","w")); os.replace(F+".tmp",F)
    res={"msg":msg,"channels":sorted(({"id":k,"name":v} for k,v in ch.items()),key=lambda x:x["name"].lower())}
    if a[0]=="feed":
        with ThreadPoolExecutor(12) as x: got=list(x.map(feed,ch))
        res["videos"]=sorted((v for _,l in got for v in l),key=lambda v:v["date"],reverse=True)
        if ch and not res["videos"]: res["msg"]="Could not load any feed"
    print(json.dumps(res))
main()
