"""Encode the 16s silent plate from Blender PNGs with ffmpeg and Noto CJK fonts.
SHOTS=/... python qa/landscape-r4/encode.py
"""
from pathlib import Path
import os
import subprocess

folder=Path(__file__).resolve().parent
art=Path(os.environ["SHOTS"])
font=Path(os.getenv("NOTO_CJK","/usr/share/fonts/opentype/noto"))
def text(t,x,y,size,color='f9eac7',face="Serif",when="1"):
    return (f"drawtext=fontfile={font}/Noto{face}CJK-Regular.ttc:text='{t}':x={x}:y={y}:"
            f"fontsize={size}:fontcolor=0x{color}:enable='{when}'")
line="b69359"
filters=["hqdn3d=6:4:6:4,nlmeans=s=5:p=5:r=7","pad=1120:576:256:0:color=0x142b29",
         "drawbox=x=0:y=0:w=256:h=576:c=0x112624:t=fill",
         "drawbox=x=255:y=0:w=1:h=576:c=0x"+line+":t=fill",
         "drawbox=x=27:y=29:w=38:h=38:c=0x9e452a:t=fill",
         text("纪",34,34,24),text("人 类 纪 元",78,40,18,'d8c498'),
         text("山 水 人 家",28,135,27,'deb873'),
         "drawbox=x=28:y=190:w=197:h=1:c=0x"+line+":t=fill",
         text("V4.1519    /    R4",29,481,16,'dcc18f','Sans'),
         text("模型展示    ·    形制示意",29,515,15,'a1b8ac','Sans')]
for i,(title,a,b) in enumerate([("农 庄","长屋与圆屋相邻","禾垄绕过晒场"),
                                 ("渡 埠","岸边停着木舟","石埠靠近林带"),
                                 ("山 口","木栅围起山口","望楼高出屋檐"),
                                 ("粮 仓","立柱托起仓房","谷物远离潮土")]):
    when=f"between(n,{i*60},{i*60+59})"
    filters += [text(f"0{i+1}    /    04",29,218,16,'d4b574','Sans',when),
                text(title,24,265,54,when=when),
                text(a,29,364,19,'dfdfbe','Sans',when),text(b,29,398,19,'dfdfbe','Sans',when)]
filters.append("format=yuv420p")
subprocess.run(["ffmpeg","-v","error","-y","-framerate","15","-i",str(art/"frame%04d.png"),
                "-vf",",".join(filters),"-frames:v","240","-an","-c:v","libx264","-preset","slow",
                "-crf","24","-movflags","+faststart",str(folder/"Shanhe-R4.mp4")],check=True)
