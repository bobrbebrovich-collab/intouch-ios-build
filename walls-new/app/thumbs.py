# python3 thumbs.py folder : ready pictures of the list of wallpapers -> thumbs/all.json
import glob,os,io,json,base64,sys;from PIL import Image
A=os.path.join(os.path.dirname(os.path.abspath(__file__)),'thumbs');os.makedirs(A,exist_ok=True);o={};n=0
for f in sorted(glob.glob(sys.argv[1]+'/*.png')):
    b=io.BytesIO();Image.open(f).convert('RGB').save(b,'WEBP',quality=64,method=6);t,i=os.path.basename(f)[:-4].split('-');o[t[0]+'-'+i]=base64.b64encode(b.getvalue()).decode();n+=len(b.getvalue())
json.dump(o,open(A+'/'+(sys.argv[2] if len(sys.argv)>2 else 'all')+'.json','w'));print(len(o),n>>10,'KB')
