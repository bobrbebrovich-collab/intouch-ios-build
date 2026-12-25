// What each wallpaper is made of: the icons that were good stay as they were, the weak ones are replaced, new ones are added
const old=require('./old-icons.json'),lib={};for(const n of['chat','sea','space','summer','travel','garden','music','sweet','magic','pets','tale'])lib[n]=Object.fromEntries(require('./'+n).big.concat(require('./'+n).small));
require('./tidy')(lib);
// clean line: no hatching, no grey fills
const lite=m=>{let p;do{p=m;m=m.replace(/<(path|circle|ellipse|rect) class="(h|s)"[^>]*\/>/g,'').replace(/<g[^>]*>(\s*)<\/g>/g,'').replace(/<clipPath[^>]*><path[^>]*><\/clipPath><g clip-path[^>]*><\/g>/g,'')}while(p!==m);return m.replace(/class="bs"/g,'class="b"').replace(/class="m"/g,'class="w"')};
const N=(set,names,s=.6)=>names.split(' ').map(n=>[set+'_'+n,s,lite(lib[set][n]),1]);
const O=(set,names,s)=>names.split(' ').map(n=>[set+'-'+n,s,old[set].icons[n],0]);
const sm=(set,names)=>names.split(' ').map(n=>['s_'+set+n,.72,lite(lib[set][n]),1]);
const base=[...O('chat','spark',.17),...O('chat','cross',.13),...O('chat','ring',.12),...O('chat','swirl',.2),...sm('chat','dot dot ring')];
const A='a0 a1 a2 a3 a4 a5 a6 a7 a8 a9';
module.exports={old,sets:{
 chat:{big:[...O('chat','camera headphones iT mail mic smile chat audio mobile reply',.86),...O('chat','heart',1.05),...N('chat','lock bell plane photo gift cal globe',.54)],small:[...base,...O('chat','read',.42),...sm('chat','mail mbub at st mht')]},
 mini:{big:[...O('chat','camera headphones iT mail mic smile chat audio mobile reply',.5),...O('chat','heart',.62),...N('chat','lock bell plane photo gift cal globe',.32)],small:[...base,...sm('chat','mht')]},
 mix:{big:[...O('chat','camera headphones iT mail mic smile chat audio mobile',.5),...O('sea','turtle shell anchor fish',.5),...O('space','planet moon rocket telescope star',.5),...O('summer','ice melon glasses sun palm peach',.5),...O('travel','camper sail compass cabin backpack pine',.5),...O('garden','leaf tea tulip butterfly bloom mushroom',.5),...O('music','radio tape cherries strawberry vinyl bolt',.5),...O('sweet','a0 a5 a6 a8',.66),...O('pets','a0 a1 a5 a9',.66),...O('tale','a6 a7 a9',.66),...N('chat','lock bell plane gift',.32),...N('music','guitar',.36),...N('travel','balloon aero',.34)],small:[...base,...sm('chat','mht st')]},
 sea:{big:[...O('sea','ray turtle shell seal crab anchor lifering fish wave',.9),...N('sea','whale octopus seahorse light jelly starfish mask coral')],small:[...base,...sm('sea','bub bub3 mfish mstar mshell wave')]},
 sea2:{big:[...O('sea2','a0 a1 a2 a3 a4 a5 a6 a8',1.2),...N('sea','octopus seahorse light coral turtle mask crab')],small:[...base,...sm('sea','bub bub3 mfish mstar mshell wave')]},
 space:{big:[...O('space','planet moon rocket ufo star comet constellation',.88),...N('space','astro scope sat rover')],small:[...base,...sm('space','st spk mplan shoot cons mmoon dd')]},
 space2:{big:[...O('space2','a0 a1 a2 a3 a4 a5 a6 a7',1.18),...O('chat','iT',.8),...N('space','astro scope sat rover')],small:[...base,...sm('space','st spk mplan shoot cons mmoon dd')]},
 summer:{big:[...O('summer','peach ice melon pop glasses sun palm sorbet',.88),...N('summer','pine cocktail orange cherry straw flip brolly')],small:[...base,...sm('summer','sl leaf drop mht msun wave blue')]},
 travel:{big:[...O('travel','camper train sail compass cabin backpack flag pine thermos sunset',.88),...N('travel','aero balloon tent mount map case fire sign')],small:[...base,...sm('travel','tree cloud pin birds mm mst')]},
 garden:{big:[...O('garden','leaf tea sprig tulip butterfly mushroom bloom pot matcha',.86),...N('garden','monstera snail cactus can rose'),...O('garden2','a9',1.16)],small:[...base,...sm('garden','leaf leaf2 mflo drop bud mshr')]},
 garden2:{big:[...O('garden2',"a0 a1 a2 a3 a4 a5 a7 a8 a9",1.16),...N('garden','can cactus snail rose daisy monstera')],small:[...base,...sm('garden','leaf leaf2 mflo drop bud mshr berry')]},
 music:{big:[...O('music','radio tape music buds cherries strawberry vinyl mic speaker bolt',.86),...O('music','heart',1.1),...N('music','guitar sax drum keys clef eguit boom',.62)],small:[...base,...sm('music','n1 n2 wv play pick bolt disc')]},
 sweet:{big:[...O('sweet',"a0 a1 a3 a4 a5 a6 a8 a9 a2",1.16),...N('sweet','lolly maca ginger cake cookie jar choco sundae')],small:[...base,...sm('sweet','mdon mcan mht spr mst gum')]},
 magic:{big:[...O('magic',"a0 a1 a2 a3 a4 a5 a7 a8 a9",1.16),...N('magic','hat ball gem caul candle broom tarot cat')],small:[...base,...sm('magic','mst spko mmoon eye vial mgem feather')]},
 pets:{big:[...O('pets','a0 a1 a2 a3 a4 a5 a6 a9',1.16),...N('pets','dog bunny hams parrot bowl collar house')],small:[...base,...sm('pets','paw mht mfish mbone ball mst mouse')]},
 tale:{big:[...O('tale','a1 a2 a3 a4 a5 a6 a7 a8 a9',1.16),...N('tale','shhouse castle hedge fox crown uni bear')],small:[...base,...sm('tale','mshr acorn leaf mst mmoon cloud tree')]},
 trip:{big:[...O('trip','beacon ray sail camper seal radio pier turtle diver shell camera train flip flag kite lifering glasses fish anchor crab palm sunset photo cherries tea ice leaf moon',.92),...N('travel','aero balloon map'),...N('summer','cocktail brolly pine'),...N('sea','whale starfish'),...N('music','guitar')],small:[...base,...sm('sea','bub3 mfish mstar wave'),...sm('travel','cloud birds pin'),...sm('summer','leaf mht')]}}};
