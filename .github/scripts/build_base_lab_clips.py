"""Extract compact full-body rotation and pelvis translation tracks from the existing test roster."""
import base64,gzip,json,struct,pathlib
root=pathlib.Path(__file__).resolve().parents[2]
with gzip.open(root/'assets/models/roster/0.glb.gz') as f:
    f.read(12); length,_=struct.unpack('<II',f.read(8)); doc=json.loads(f.read(length))
    f.read(8); data=f.read()
mapping={'Hips':'pelvis','Spine':'spine_01','Chest':'spine_03','Neck':'neck_01','Head':'Head'}
for side in ('L','R'):
    for a,b in [('Clavicle','clavicle'),('UpperArm','upperarm'),('ForeArm','lowerarm'),('Hand','hand'),('Thigh','thigh'),('Shin','calf'),('Foot','foot')]:
        mapping[a+'_'+side]=b+'_'+side.lower()
    for digit in ('Thumb','Index','Middle','Ring','Pinky'):
        for joint in range(1,4):
            mapping[f'{digit}_{joint}_{side}']=f'{digit.lower()}_{joint:02d}_{side.lower()}'
def accessor(i):
    a=doc['accessors'][i]; v=doc['bufferViews'][a['bufferView']]
    assert a['componentType']==5126
    width={'SCALAR':1,'VEC3':3,'VEC4':4}[a['type']]
    offset=v.get('byteOffset',0)+a.get('byteOffset',0)
    return [struct.unpack_from('<'+'f'*width,data,offset+j*v.get('byteStride',width*4)) for j in range(a['count'])]
result={}
for clip in doc['animations']:
    if not clip['name'].startswith('FDFD_'): continue
    tracks={}
    for ch in clip['channels']:
        target=ch['target']; node=doc['nodes'][target['node']]
        if node.get('name') not in mapping or target['path'] not in ('rotation','translation'): continue
        if target['path']=='translation' and node.get('name')!='Hips': continue
        assert node.get('rotation',[0,0,0,1])==[0,0,0,1]
        s=clip['samplers'][ch['sampler']]; times=accessor(s['input']); rotations=accessor(s['output'])
        # Source clips are uniformly baked at 30fps. Keep every third sample plus endpoint.
        ids=list(range(0,len(times),3))
        if ids[-1]!=len(times)-1: ids.append(len(times)-1)
        if target['path']=='translation':
            origin=node.get('translation',[0,0,0])
            buf=b''.join(struct.pack('<4h',min(32767,round(times[i][0]*1000)),*(round((x-o)*1000) for x,o in zip(rotations[i],origin))) for i in ids)
            tracks['@pelvis']=base64.b64encode(buf).decode()
            continue
        buf=b''.join(struct.pack('<5h',min(32767,round(times[i][0]*1000)),*(max(-32767,min(32767,round(x*32767))) for x in rotations[i])) for i in ids)
        tracks[mapping[node['name']]]=base64.b64encode(buf).decode()
    result[clip['name'][5:]]=tracks
out=root/'dev/base_characters/clips.json'
out.write_text(json.dumps(result,separators=(',',':'))+'\n')
print('Extracted',len(result),'clips',out.stat().st_size,'bytes')
