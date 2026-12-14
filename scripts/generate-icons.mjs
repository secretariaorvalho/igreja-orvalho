// Dependency-free PNG rendition of the existing IBO icon for mobile installation.
import {writeFile} from 'node:fs/promises';
import {deflateSync} from 'node:zlib';
import {join} from 'node:path';
const crc=b=>{let c=0xffffffff;for(const v of b){c^=v;for(let i=0;i<8;i++)c=(c>>>1)^((c&1)?0xedb88320:0);}return (c^0xffffffff)>>>0;};
function chunk(name,data){const body=Buffer.concat([Buffer.from(name),data]);const len=Buffer.alloc(4),check=Buffer.alloc(4);len.writeUInt32BE(data.length);check.writeUInt32BE(crc(body));return Buffer.concat([len,body,check]);}
const outline=[[256,80]];
function curve(a,b,c,d){for(let i=1;i<=80;i++){let t=i/80,u=1-t;outline.push([u*u*u*a[0]+3*u*u*t*b[0]+3*u*t*t*c[0]+t*t*t*d[0],u*u*u*a[1]+3*u*u*t*b[1]+3*u*t*t*c[1]+t*t*t*d[1]]);}}
curve([256,80],[216,155],[133,234],[133,307]);
curve([133,307],[133,471],[379,471],[379,307]);
curve([379,307],[379,234],[296,155],[256,80]);
function inside(x,y){let v=false;for(let i=0,j=outline.length-1;i<outline.length;j=i++){const [a,b]=outline[i],[c,d]=outline[j];if((b>y)!==(d>y)&&x<(c-a)*(y-b)/(d-b)+a)v=!v;}return v;}
function line(x,y,a,b,c,d){const t=Math.max(0,Math.min(1,((x-a)*(c-a)+(y-b)*(d-b))/((c-a)**2+(d-b)**2)));return Math.hypot(x-a-t*(c-a),y-b-t*(d-b))<=10;}
export async function generateIcons(out){
 for(const size of [180,192,512]){
 const raw=Buffer.alloc(size*(1+size*3));
 for(let y=0;y<size;y++)for(let x=0;x<size;x++){
 let X=(x+.5)*512/size,Y=(y+.5)*512/size;
 const rgb=line(X,Y,256,209,256,351)||line(X,Y,201,264,311,264)?[232,238,242]:inside(X,Y)?[43,143,163]:[13,47,56];
 const off=y*(1+size*3)+1+x*3;raw.set(rgb,off);
 }
 const header=Buffer.alloc(13);header.writeUInt32BE(size,0);header.writeUInt32BE(size,4);header[8]=8;header[9]=2;
 const png=Buffer.concat([Buffer.from([137,80,78,71,13,10,26,10]),chunk('IHDR',header),chunk('IDAT',deflateSync(raw)),chunk('IEND',Buffer.alloc(0))]);
 await writeFile(join(out,size===180?'apple-touch-icon.png':'icon-'+size+'.png'),png);
 }
}
