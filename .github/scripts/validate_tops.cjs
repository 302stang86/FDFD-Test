const fs=require('fs'),vm=require('vm'),zlib=require('zlib'),assert=require('assert/strict'),THREE=require(process.env.THREE_R128 || 'three');
const path=process.argv[2] || 'dev/character_editor.html',html=fs.readFileSync(path,'utf8'),src=html.slice(html.indexOf('const DEG ='),html.indexOf('/* ================= baked cloth textures'));
const c=vm.createContext({THREE,window:{},console:{...console,error:(...args)=>{throw Error(args.map(String).join(' '));}},addGarmentGraphics:()=>{},patchCanvas:()=>null});
vm.runInContext(src,c);
const payload=zlib.inflateSync(Buffer.from(c.window.MH_ASSET,'base64')),hl=payload.readUInt32LE(0),hdr=JSON.parse(payload.subarray(4,4+hl).toString()),buf=payload.buffer.slice(payload.byteOffset,payload.byteOffset+payload.byteLength);
c.hdr=hdr;c.buf=buf;c.hl=hl;
vm.runInContext(`const TY={float32:Float32Array,uint16:Uint16Array,uint8:Uint8Array,int16:Int16Array,uint32:Uint32Array};MH.A={};MH.hdr=hdr;hdr.sections.forEach(s=>MH.A[s.name]=new TY[s.dtype](buf,4+hl+s.off,s.shape.reduce((a,b)=>a*b,1)));let off=0;hdr.targets.forEach((t,i)=>{MH.tix[t.name]=i;MH.tstart[i]=off;off+=t.n});hdr.mods.forEach((m,i)=>MH.modIx[m.key]=i);MH.mods=hdr.mods;MH.ready=true;buildHairMH=()=>[];`,c);
const result=vm.runInContext(`(()=>{
 const styles=['tee','tank','coat','workcoat','coverall','crop','tunic','turtle','long','vest','jersey','turnout','tube','croptank','sweater','hoodie'];
 const result=[];
 for(const sex of ['male','female'])for(const top of styles){
  const S={...DEFAULTS,sex,figure:sex==='female'?.1:.88,height:sex==='female'?1.65:1.78,top,bottom:'pants',hair:'none',topOpening:'partial',topClosure:'buttons',topOuterPocket:'four',topUnder:'tee'};
  const res=buildBodyMH(S), parts=res.parts;
  const names=parts.map(p=>p.name);
  if(!names.includes('Top'))throw Error(top+' missing top');
  for(const p of parts){const a=p.geo.attributes.position.array;if(!a.every(Number.isFinite))throw Error(top+' non-finite '+p.name);}
  result.push({sex,top,hem:names.includes('TopHem'),collar:names.includes('TopCollar'),fold:names.includes('TopCollarFold'),under:names.includes('TopUnderShirt'),fastener:names.includes('OuterFastener'),pocket:names.some(n=>n.startsWith('OuterChestPocket')),lower:names.some(n=>n.startsWith('OuterLowerPocket')),count:parts.length});
 }
 return result;
})()`,c);
for(const r of result){
 if(r.top==='hoodie'){assert.equal(r.hem,false);assert.equal(r.under,false);}
 else assert.equal(r.hem,true,r.sex+' '+r.top+' hem');
 if(['coat','workcoat','coverall','vest','turnout'].includes(r.top))for(const k of ['under','collar','fastener','pocket','lower'])assert.equal(r[k],true,r.sex+' '+r.top+' '+k);
 if(r.top==='turtle')assert.equal(r.fold,true);
}
const modes=vm.runInContext(`(()=>{
 const reports=[];
 for(const opening of ['closed','partial','open'])for(const closure of ['zip','buttons','snaps','none']){
  const S={...DEFAULTS,figure:.1,top:'workcoat',bottom:'pants',topOpening:opening,topClosure:closure,topUnder:'none',topOuterPocket:'none',topCollar:'none'};
  const res=buildBodyMH(S),names=res.parts.map(p=>p.name),top=res.parts.filter(p=>p.name==='Top').map(p=>new THREE.Mesh(p.geo,new THREE.MeshBasicMaterial({side:THREE.DoubleSide})));
  const ray=new THREE.Raycaster(new THREE.Vector3(0,.72*S.height,S.height),new THREE.Vector3(0,0,-1));const hit=ray.intersectObjects(top,false)[0];
  reports.push({opening,closure,under:names.includes('TopUnderShirt'),collar:names.includes('TopCollar'),pocket:names.some(n=>n.startsWith('OuterChestPocket')),fastener:names.includes('OuterFastener'),zip:names.includes('OuterZipTape'),front:!!hit&&hit.point.z>res.J[2].z});
 }
 return reports;
})()`,c);
for(const r of modes){assert.equal(r.under,false);assert.equal(r.collar,false);assert.equal(r.pocket,false);assert.equal(r.fastener,['buttons','snaps'].includes(r.closure),JSON.stringify(r));assert.equal(r.zip,r.closure==='zip',JSON.stringify(r));assert.equal(r.front,r.opening==='closed',JSON.stringify(r));}
console.log('PASS: '+result.length+' garment/body combinations, '+modes.length+' closure/opening combinations.');
