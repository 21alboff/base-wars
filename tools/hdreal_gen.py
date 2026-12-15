"""Пишет tests/preview/hdreal.luau из assets/HDModels.rbxmx: детали как коробки, пивоты, атрибуты."""
import xml.etree.ElementTree as ET, base64, struct, sys
r=ET.parse('assets/HDModels.rbxmx').getroot()
out=["return function(store)","local function cf(...) return CFrame.new(...) end"]
n=[0]
refs={}
def props(it):
    d={}
    for p in it.find('Properties'): d[p.get('name')]=p
    return d
def cfs(el):
    v=[el.find(k).text for k in ('X','Y','Z','R00','R01','R02','R10','R11','R12','R20','R21','R22')]
    return "cf(%s)"%",".join(v)
def attrs(b):
    res={}
    if not b: return res
    cnt=struct.unpack('<I',b[:4])[0];pos=4
    for _ in range(cnt):
        l=struct.unpack('<I',b[pos:pos+4])[0];pos+=4;k=b[pos:pos+l].decode();pos+=l
        t=b[pos];pos+=1
        if t==2:
            l=struct.unpack('<I',b[pos:pos+4])[0];pos+=4;v=b[pos:pos+l].decode();pos+=l
        elif t==3: v=bool(b[pos]);pos+=1
        elif t==5: v=struct.unpack('<f',b[pos:pos+4])[0];pos+=4
        elif t==6: v=struct.unpack('<d',b[pos:pos+8])[0];pos+=8
        else: raise Exception("attr type %d for %s"%(t,k))
        res[k]=v
    return res
def emit(it,parent):
    n[0]+=1; me="i%d"%n[0]
    c=it.get('class'); p=props(it)
    isPart=c in('MeshPart','Part')
    cls='Part' if isPart else ('Model' if c=='Model' else 'Folder')
    if c not in('MeshPart','Part','Model','Folder'): return
    out.append('local %s = Instance.new("%s")'%(me,cls))
    out.append('%s.Name = "%s"'%(me,p['Name'].text))
    if isPart:
        s=p['size']; out.append('%s.Size = Vector3.new(%s,%s,%s)'%(me,s.find('X').text,s.find('Y').text,s.find('Z').text))
        out.append('%s.CFrame = %s'%(me,cfs(p['CFrame'])))
        out.append('%s:SetAttribute("__mesh", %s)'%(me,'true' if c=='MeshPart' else 'false'))
    pp=p.get('PrimaryPart'); prim=pp.text if (c=='Model' and pp is not None and pp.text and pp.text!='null') else None
    refs[it.get('referent')]=me
    if c=='Model' and not prim:
        w=p.get('WorldPivotData')
        if w is not None and w.find('CFrame') is not None: out.append('%s.WorldPivot = %s'%(me,cfs(w.find('CFrame'))))
        sf=p.get('ScaleFactor')
        if sf is not None and abs(float(sf.text)-1)>1e-6: out.append('-- ScaleFactor %s %s'%(p['Name'].text,sf.text)); print('ScaleFactor',p['Name'].text,sf.text,file=sys.stderr)
    a=p.get('AttributesSerialize')
    if a is not None and a.text:
        for k,v in attrs(base64.b64decode(a.text)).items():
            if k.startswith('RBX_'): continue
            lv = ('"%s"'%v) if isinstance(v,str) else (str(v).lower() if isinstance(v,bool) else repr(v))
            out.append('%s:SetAttribute("%s", %s)'%(me,k,lv))
    for ch in it.findall('Item'): emit(ch,me)
    if prim: out.append('%s.PrimaryPart = %s'%(me,refs[prim]))
    out.append('%s.Parent = %s'%(me,parent))
top=r.find('Item')
for tpl in top.findall('Item'): emit(tpl,'store')
out.append("end")
open('tests/preview/hdreal.luau','w').write("\n".join(out))
print(n[0])
