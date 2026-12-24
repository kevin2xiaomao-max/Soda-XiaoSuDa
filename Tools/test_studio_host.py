"""Exercise the actual pure Swift crop and readability math on a Swift host."""
from pathlib import Path
import subprocess, shutil, tempfile
def program():
    raw=(Path(__file__).resolve().parents[1]/'App/Studio.swift').read_text(encoding='utf8')
    return 'import Foundation\n'+raw[raw.index('enum StudioMath'):raw.index('enum StudioZone')]+'''
for window in [CGSize(width:390,height:844), CGSize(width:844,height:390)] {
    for source in [CGSize(width:700,height:1900),CGSize(width:2048,height:700)] {
        for zoom in [1.0,1.8,4.0] {
            let scale = StudioMath.scale(window,source,zoom)
            precondition(source.width*scale+0.001 >= window.width)
            precondition(source.height*scale+0.001 >= window.height)
        }
    }
}
precondition(StudioMath.position(0,100,0)==0)
precondition(StudioMath.position(0,50,200)==0.5)
precondition(StudioMath.position(0,500,200)==1)
precondition(StudioMath.position(0,-500,200) == -1)
for dark in [true,false] {
    let low = StudioMath.minimumVeil(luminance:0,brightness:0,dark:dark,increased:false)
    let high = StudioMath.minimumVeil(luminance:1,brightness:0,dark:dark,increased:false)
    precondition(dark ? high > low : low > high)
    precondition(StudioMath.minimumVeil(luminance:0.7,brightness:0.2,dark:dark,increased:true) > max(low,high))
}
print("Studio geometry and contrast PASS")
'''
if __name__=='__main__':
    if not shutil.which('swift'): raise SystemExit('NOT RUN: swift unavailable')
    with tempfile.TemporaryDirectory() as d:
        file=Path(d)/'StudioMath.swift'
        file.write_text(program(),encoding='utf8')
        subprocess.run(['swift',str(file)],check=True)
