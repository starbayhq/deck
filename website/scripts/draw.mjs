// Deck’s cabin in the hills. Run “node scripts/draw.mjs” to redraw the four SVGs in src/assets/art/.
// It needs only Node. Look at both themes after a change, on a phone and on a wide screen.
import { writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'

// Starship Dawn and Day. The same lamps burn in both paintings.
const ink='#11181a', dark='#172023', slate='#1e282b', rail='#2b383b', pine='#486356',
  sage='#8ea399', fern='#a7c489', sea='#80c1b2', teal='#166c60', blue='#8fb4df',
  ocean='#316397', ivory='#fff1d8', paper='#fff8e9', milk='#e2dac1', pearl='#f4ebd7',
  amber='#ffab73', sienna='#a4420a', gold='#e6bf7c', orange='#f39c5d', light='#ffda98',
  blush='#e7a0af', red='#af3433', coral='#fb948e'
const mix = (a,b,t=.5) => '#'+[1,3,5].map(i=>Math.round(
  (1-t)*parseInt(a.slice(i,i+2),16)+t*parseInt(b.slice(i,i+2),16)
).toString(16).padStart(2,'0')).join('')
let day, mobile, svg, seed
const tone=(a,b)=>day?b:a
const rand=(a=0,b=1)=>a+(b-a)*((seed=Math.imul(seed,1664525)+1013904223>>>0)/4294967296)
const n=x=>Math.round(x*100)/100
const fmt=s=>String(s).replace(/-?\d+\.\d{3,}/g,x=>n(+x))
const attr=a=>a===1?'':` opacity="${n(a)}"`
function group(id='',transform='',opacity=1) {
  svg+=`<g${id?' id="'+id+'"':''}${transform?' transform="'+fmt(transform)+'"':''}${attr(opacity)}>\n`
}
const at=(x,y,s=1,id='',rot=0)=>group(id,`translate(${x} ${y}) scale(${s})`+(rot?` rotate(${rot})`:''))
const end=()=>svg+='</g>\n'
const path=(c,d,a=1)=>svg+=`<path fill="${c}" d="${fmt(d)}"${attr(a)}/>\n`
const points=p=>Array.isArray(p)?p.flat().map(n).join(' '):fmt(p)
const p=(c,xy,a=1)=>path(c,'M'+points(xy)+'Z',a)
const stroke=(c,w,d,a=1)=>svg+=`<path fill="none" stroke="${c}" stroke-width="${n(w)}" d="${fmt(d)}"${attr(a)}/>\n`
const l=(c,w,xy,a=1)=>stroke(c,w,'M'+points(xy),a)
const box=(c,x,y,w,h,a=1)=>path(c,`M${x} ${y}h${w}v${h}h${-w}Z`,a)
const dot=(c,x,y,r,a=1)=>svg+=`<circle cx="${n(x)}" cy="${n(y)}" r="${n(r)}" fill="${c}"${attr(a)}/>\n`
function clip(id,d) {
  svg+=`<defs><clipPath id="${id}"><path d="${fmt(d)}"/></clipPath></defs><g clip-path="url(#${id})">\n`
}
// Evergreen silhouettes. Each branch whorl reaches down towards the next.
function fir(x,y,h,c,lit,full=1) {
  if(mobile && x+h*.26<668)return
  const width=h*rand(.121,.193)*full, lean=rand(-.025,.025)*h, levels=h>100?11:h>40?8:5
  let b=[x+lean,y-h],a=[x+lean,y-h]
  for(let i=1;i<=levels;i++){
    let t=i/(levels+1.35),cx=x+lean*(1-t),cy=y-h+t*h,w=width*Math.pow(t,.82)
    for(let s of [-1,1]){
      let d=s<0?b:a
      d.push(cx+s*w*rand(.75,1.19),cy+rand(0,.045)*h)
      if(h>80)d.push(cx+s*w*.64,cy+.004*h,cx+s*w*.75,cy+.033*h)
      d.push(cx+s*w*rand(.16,.48),cy-h*.019)
    }
  }
  let trunk=[x-h*.012,y,x+h*.012,y],q=[...b,...trunk]
  for(let i=a.length-2;i>=0;i-=2)q.push(a[i],a[i+1])
  // Relative, whole-unit cuts keep the many overlapping firs compact.
  const cut=q.map(Math.round)
  path(c,'M'+cut[0]+' '+cut[1]+'l'+cut.slice(2).map((v,i)=>v-cut[i]).join(' ').replaceAll(' -','-')+'Z')
  if(lit) {
    for(let i=2;i<b.length;i+=10) {
      const bx=b[i],by=b[i+1]
      p(lit,[bx,by,bx+(x-bx)*.95,by-h*.096,bx+(x-bx)*rand(.3,.8),by-h*.025])
    }
  }
}
function grove(from,to,baseline,low,high,c) {
  for (let x=from;x<to;) {
    const h=low+(high-low)*rand()**1.7
    fir(x,baseline(x),h,c)
    x+=rand(.19,.42)*h
  }
}
function stone(x,y,w,h,lit,flat,lower) {
  const i=rand(.23,.55),j=rand(.69,.88)
  p(flat,[x,y,x+w*.17,y-h*.67,x+w*i,y-h,x+w*j,y-h*.78,x+w,y-h*.16,x+w*.74,y+h*.03,x+w*.29,y+h*.09])
  p(lit,[x,y,x+w*.17,y-h*.67,x+w*i,y-h,x+w*j,y-h*.78,x+w*.41,y-h*.68])
  p(lower,[x+w*.4,y+h*.06,x+w*j,y-h*.78,x+w,y-h*.16,x+w*.74,y+h*.03])
}

function ship(){
  at(1001,685,1.13,'the-returning-ship')
  const hull=tone(mix(milk,sage,.73),mix(milk,sage,.33)), cool=tone(mix(pine,blue,.24),mix(sea,sage,.56)), side=tone(mix(teal,slate,.67),mix(teal,pine))
  // A lifting body with swept twin landing booms, inset canopy and a service hatch.
  p(ink,'-14 -53 15 -53 21 -16 8 -16 5 -8 -7 -8 -11 -16 -20 -16')
  for (let s of [-1,1]){
    group('',`scale(${s} 1)`)
    p(ink,'15 -47 27 -35 41 -4 46 -4 46 0 29 0 29 -4 35 -5 15 -26')
    p(cool,'15 -39 20 -86 27 -70 43 -21 42 -12 25 -25')
    p(side,'21 -50 26 -56 42 -12 25 -25')
    p(hull,'24 -76 29 -70 43 -21 35 -37')
    box(amber,30,-4,15,2)
    end()
  }
  p(hull,'-21 -31 -26 -71 -23 -113 -14 -143 -3 -160 4 -164 13 -150 24 -116 27 -69 21 -31 16 -23 -14 -23')
  p(cool,'4 -164 11 -128 10 -66 7 -23 16 -23 21 -31 27 -69 24 -116 13 -150')
  p(side,'13 -150 18 -124 21 -94 19 -48 16 -23 21 -31 27 -69 24 -116')
  p(side,'-21 -116 -9 -124 11 -124 16 -117 18 -97 -23 -97')
  p(ink,'-22 -115 -11 -122 9 -122 14 -116 15 -98 -23 -98')
  p(amber,'-20 -113 -10 -119 -3 -119 -4 -101 -21 -101M0 -119 8 -119 12 -114 13 -101 -1 -101')
  p(light,'-20 -113 -10 -119 -7 -119 -18 -101 -21 -101')
  l(side,1.5,'-19 -127 10 -127 20 -125M-24 -92 22 -92M-25 -60 25 -60M-20 -32 20 -32')
  box(side,-15,-84,14,18)
  box(cool,-13,-82,10,14)
  box(ink,-11,-80,6,5)
  p(sienna,'-25 -59 24 -59 23 -50 -24 -50')
  p(orange,'-25 -59 10 -59 9 -50 -24 -50')
  p(side,'-6 -46 2 -43 3 -5 -6 -5')
  p(ink,'-6 -26 -3 -41 -3 -4 6 -4 6 0 -12 0 -12 -4 -6 -4')
  end()
}

function quietSky(){
  seed=2321
  group('open-sky')
  const bg=tone(ink,paper),blueHour=tone(mix(ink,ocean,.12),mix(amber,paper,.44))
  box(bg,-100,-610,2300,1640)
  p(mix(bg,blueHour,.25),'-10 719 352 754 802 735 909 711 1233 478 1637 191 2040 113 2040 905 -10 939')
  p(mix(bg,blueHour,.57),'-10 717 373 772 813 748 1034 672 1398 400 2100 390 2100 1020 -10 1020')
  p(blueHour,'-10 734 381 776 680 769 935 710 1249 531 2010 490 2010 937 -10 937')
  for(let i=0;i<292;i++) {
    const x=rand(0,2000),y=rand(-480,747)
    if((!mobile && x<916&&y>83&&y<716) || Math.hypot(x-1088,y-181)<45)continue
    if(y<(mobile?85:4)||mobile&&x<666)continue
    dot(tone(i%3?ivory:sea,i%3?sage:sienna),x,y,rand(.65,1.96),rand(.21,.69)*tone(1,.68))
  }
  for (const [x,y,r] of [[797,342,1.7],[830,433,1.7],[969,409,2.2],[941,397,1.8],[954,460,1.4],[1084,356,1.7],[1124,309,2.35],[1158,294,1.4],[1187,247,1.3],[1226,262,1.5],[1254,113,1.6],[1325,180,1],[780,634,1.4],[967,132,1.6],[1643,130,2],[1758,55,1.4],[1510,104,1.2]]) {
    if((mobile&&y>85)||(!mobile&&x>923))dot(tone(ivory,teal),x,y,r,.85)
  }
  dot(tone(mix(amber,coral),mix(sienna,orange,.34)),1088,181,6.3)
  dot(tone(mix(light,amber),orange),1086.4,179.4,2.6,.7)
  end()
}
// A sliver of the bay on the valley floor. The spurs and their firs stand in front of it.
// The phone drawing starts to the right of it.
function distantBay(){
  const water=tone(mix(slate,blue,.27),mix(mix(sea,blue,.4),paper,.3)), far=tone(mix(slate,blue,.17),mix(teal,blue,.62)),
    glow=tone(mix(blue,ivory,.2),mix(paper,amber,.22))
  p(water,'60 859 640 859 640 930 60 930')
  // The ridge darkens the water below it. Two low points close the bay at either end.
  box(far,60,859,580,4.5)
  p(far,'60 860 122 853 187 855 243 860M452 860 503 855 571 851 640 853 640 860')
  // Light lies in a few long, flat pieces, closer together towards the far shore.
  p(glow,'309 872 352 870.6 398 872 347 873.6',tone(.62,.85))
  p(glow,'331 878 384 876 437 878.4 379 880.4',tone(.5,.75))
  p(glow,'272 884 318 881.8 371 884 322 886.8',tone(.55,.8))
  p(glow,'338 891 377 889 409 891.4 371 893.6',tone(.4,.6))
}
function hills(){
  group('mountain-pass')
  const distant=tone(mix(ink,ocean,.19),mix(milk,blush,.48)), ice=tone(mix(rail,blue,.29),mix(paper,milk,.45)),
    east=tone(mix(ink,ocean,.32),mix(blue,sage,.43)), west=tone(mix(dark,blue,.17),mix(milk,blue,.58)),
    branch=tone(mix(ink,teal,.19),mix(teal,sage,.58)),shade=tone(mix(ink,slate,.51),mix(pine,sage,.45))
  p(distant,'-10 714 69 749 171 773 344 786 493 779 690 751 835 731 998 688 1158 512 1269 452 1481 262 1563 196 1630 174 1714 118 1774 135 1874 94 2010 84 2010 1008 -10 1008')
  p(east,'1174 559 1317 418 1463 314 1633 244 1751 172 1797 183 1874 123 2010 90 2010 1034 1037 908')
  p(mix(west,distant,.53),'1513 279 1633 244 1751 172 1797 183 1874 123 2010 90 1886 151 1867 147 1812 212 1768 209 1639 275')
  p(ice,'1797 183 1874 123 2010 90 1930 111 1881 131 1844 166',tone(.32,.92))
  p(west,'-10 714 56 742 170 777 355 790 536 779 642 772 786 755 963 702 1097 629 1266 507 1597 372 1877 299 2010 187 2010 1031 -10 1031')
  p(east,'-10 714 60 746 165 783 318 798 446 796 494 786 682 784 785 753 839 748 1064 780 1534 694 1614 504 1898 338 2010 270 2010 1040 -10 1040')
  p(ice,'-10 714 56 742 170 777 86 760 47 747M694 780 789 751 963 702 881 739',tone(.55,1))
  p(tone(mix(slate,ocean,.21),mix(teal,blue,.45)),'-10 725 130 796 318 826 461 809 551 810 648 789 824 769 963 718 1281 540 1741 305 2040 261 2040 1043 -10 1043')
  if(!mobile)distantBay()
  seed=930
  // A string of distant spurs. The nearest firs turn almost black.
  grove(90,601,x=>913-((x-243)/73)**2*1.42,19,45,branch)
  p(branch,'-10 825 130 899 240 912 376 904 566 875 659 859 761 824 881 796 991 787 1032 920 -10 990')
  p(shade,'-10 780 191 885 289 912 471 901 673 864 782 834 902 863 1015 904 1161 929 -10 989')
  grove(-10,216,x=>842+x*.41,33,92,shade)
  grove(463,759,x=>895-(x-469)*.235,22,59,shade)
  p(ink,'-10 803 136 883 270 922 -10 966',tone(.78,.3))
  end()
}

// Grass grows in uneven clumps. A few tips catch the light even in the shade.
function tuft(x,y,h,base,tip=base,count=7) {
  if(mobile && x+h<667)return
  const blades=['','']
  const drift=rand(-.28,.34)
  for(let i=0;i<count;i++){
    const t=i/(count-1)-.5, a=x+t*h*.87, b=y-rand(-.03,.11)*h,
      u=a+(t*.98+drift)*h,v=b-(1-Math.abs(t)*.6)*rand(.49,1.05)*h
    blades[i%3===0?1:0]+='M'+Math.round(a)+' '+Math.round(b)+' '+Math.round(u)+' '+Math.round(v)+'l'+Math.round(a-u+rand(.07,.21)*h)+' '+Math.round(b-v)+'Z'
  }
  path(base,blades[0])
  path(tip,blades[1])
}
function meadow(){
  group('hillside')
  seed=344
  const hill=tone(mix(mix(pine,slate,.57),ink,.4),mix(fern,pine,.33)), lea=tone(mix(pine,teal,.39),mix(fern,milk,.23)),
    hazel=tone(mix(pine,slate,.49),mix(pine,fern,.59)), bank=tone(mix(ink,teal,.28),mix(teal,pine,.67)),
    shadow=tone(mix(ink,pine,.19),mix(rail,pine,.62)),side=tone(mix(slate,teal,.25),mix(pine,fern,.28))
  // Overlapping ground planes, rising from the near pasture to the pad.
  p(hill,'-20 978 200 923 356 895 492 867 562 869 658 827 758 791 885 734 984 712 1146 721 1480 812 2014 862 2014 1260 -20 1260')
  p(hazel,'169 960 456 879 549 876 680 819 758 791 896 730 1015 715 1097 709 1201 799 972 856 830 859 691 936 581 904 413 935')
  p(lea,'432 910 576 859 680 819 758 791 886 733 947 728 843 778 689 816 624 856 560 874')
  p(hill,'266 978 463 900 614 878 700 848 829 814 985 784 1170 761 1112 838 788 949 597 946')
  p(bank,'-20 878 140 910 225 955 296 975 465 929 584 911 733 884 862 883 1102 849 1946 833 2030 940 2030 1230 -20 1230')
  p(hill,'-5 955 268 994 409 953 571 904 720 866 851 852 1350 920 1107 1081 1366 1183 664 1178 295 1113 -5 1108')
  p(side,'-7 949 270 988 434 936 546 911 643 888 699 883 594 913 528 926 467 928 351 980 288 988 204 1007')
  p(shadow,'-20 889 150 944 260 995 390 1028 582 994 736 1027 800 1088 955 1121 1177 1122 1534 1076 1780 998 1771 904 2020 845 2020 1260 -20 1260')
  p(bank,'205 1005 455 1010 592 951 726 926 805 885 861 871 972 870 941 1013 1000 1091 762 1145 619 1075 456 1083')
  p(hill,'284 984 541 920 626 901 754 877 684 941 536 977 465 1006')
  // Fir breaks along the track. Keep the skyline of the ship clear.
  for(const [x,y,h] of [[263,964,65],[410,926,116],[444,920,76],[520,904,130],[558,895,96],[590,896,56],[682,845,98],[711,815,58],[743,814,61],[807,774,61],[832,774,51]]){
    fir(x,y,h,bank,side)
    p(bank,[x-h*.43,y+h*.27,x-h*.04,y-3,x+h*.1,y-1])
  }
  for(const [x,y,h] of [[79,988,168],[147,968,97],[182,972,126],[318,1010,106],[352,998,82],[373,1001,56],[635,1015,142],[678,995,87],[725,1011,56]]){
    fir(x,y,h,shadow,bank)
    p(shadow,[x-h*.42,y+h*.24,x-h*.08,y-3,x+h*.06,y])
  }
  for(const [x,y,w,h] of [[458,996,77,28],[507,982,42,16],[601,955,38,14],[649,856,29,14],[714,840,18,8],[489,922,24,13],[440,933,34,11],[752,995,54,21]]){
    stone(x,y,w,h,hazel,bank,shadow)
  }
  for(const [x,y,h] of [[523,990,18],[581,973,33],[454,955,26],[478,950,15],[622,919,18],[538,913,16],[764,943,22],[689,881,13],[756,852,15],[831,788,9],[892,767,8]]){
    tuft(x,y,h,bank,hazel)
  }
  end()
}
function launchSite(){
  group('landing')
  const base=tone(mix(ink,pine,.35),mix(teal,slate,.44)), shadow=tone(mix(ink,teal,.11),mix(teal,pine,.33)),
    rock=tone(mix(slate,blue,.16),mix(teal,sage,.63)),rim=tone(mix(rail,sage,.59),mix(sage,milk,.67)),
    grass=tone(mix(pine,slate,.13),mix(fern,pine,.31)), grasslit=tone(mix(pine,fern,.22),mix(fern,light,.36))
  p(grass,'728 808 848 744 937 696 1020 687 1068 693 1198 747 985 764 905 752 831 759')
  p(shadow,'990 701 1053 692 1184 756 1088 746 1053 768 1004 769 959 783 905 784')
  p(rock,'1012 711 1043 694 1139 722 1099 746 1068 732 1031 744 1004 761 951 774 983 739')
  p(base,'1061 715 1098 735 1081 754 1029 761 1055 742 1022 748')
  p(grasslit,'803 767 868 731 931 697 984 693 939 712 911 711')
  p(grass,'969 701 1053 693 1081 699 1145 726 1052 710 1009 714 984 737 981 716')
  p(ink,'928 685 1068 685 1068 695 1002 700 928 695')
  p(rim,'928 685 959 679 1041 679 1068 685 1002 688')
  for(let x of [938,1054])box(amber,x,685,5,2)
  ship()
  for(let [x,y,h] of [[943,703,11],[913,713,10],[1073,703,13],[1092,709,8],[987,728,8],[799,778,11],[752,795,12]])tuft(x,y,h,base,grasslit)
  // A footpath winds round the rocks. The low guide lights grow as they approach us.
  const trail=tone(mix(rail,gold,.24),mix(gold,milk,.53)),shade=tone(mix(pine,rail,.52),mix(pine,gold,.43))
  p(trail,'958 698 977 699 944 720 883 741 838 772 848 781 926 802 948 827 939 852 834 920 742 1093 592 1081 713 958 888 839 898 823 889 810 816 789 810 767 866 736 933 716')
  p(shade,'972 700 977 699 944 720 883 741 838 772 848 781 926 802 948 827 939 852 834 920 742 1093 654 1060 777 932 919 845 925 821 917 806 826 779 831 764 877 739 941 718')
  for(let [x,y,h] of [[911,719,9],[861,737,11],[818,762,13],[828,800,16],[878,822,19],[856,853,21],[785,906,24]]){
    if(!day){
      at(x,y,h)
      p(orange,'-.24 -.62 .24 -.62 1.78 .29 -1.48 .4',.19)
      p(orange,'-1.69 .28 -.4 -.05 1.33 .01 1.78 .29 .93 .55 -.74 .46',.32)
      p(amber,'-.31 -.49 .29 -.49 .96 .21 -.95 .17',.35)
      end()
    }
    p(tone(amber,gold),[x-h*1.28,y+4,x,y-h*.24,x+h*1.05,y+3,x+h*.36,y+6],.56)
    box(ink,x-h*.14,y-h,h*.28,h)
    box(amber,x-h*.2,y-h,h*.4,h*.48)
    box(light,x-h*.17,y-h,h*.34,h*.22)
    box(ink,x-h*.26,y-h-1,h*.52,2)
  }
  end()
}
function evergreenSlope(){
  seed=99
  group('western-woods')
  const back=tone(mix(rail,teal,.16),mix(teal,sage,.48)),middle=tone(mix(ink,pine,.25),mix(pine,teal,.43)),
    near=tone(ink,mix(ink,teal,.43)), rock=tone(rail,mix(pine,blue,.34)),edge=tone(mix(rail,sea,.38),sage)
  grove(1717,2030,x=>818-(x-1587)*.4,120,326,back)
  p(back,'1576 836 1678 669 1828 629 1941 567 2040 552 2040 947 1576 956')
  for(let [x,y,h] of [[1684,606,271],[1745,635,411],[1808,666,354],[1895,673,454],[1978,622,477],[2017,692,317]])fir(x,y,h,middle,back)
  grove(1710,2040,x=>900-(x-1710)*.19,232,449,middle)
  for(let [x,y,h] of [[1728,810,369],[1796,821,376],[1889,835,471],[1946,886,305],[2013,821,510]])fir(x,y,h,near,middle)
  p(near,'1707 908 1834 795 1951 770 2020 729 2020 1158 1817 1089')
  p(rock,'1809 1040 1851 967 1911 853 2020 813 2020 1167 1545 1141')
  p(edge,'1784 1056 1851 967 1911 853 2020 813 1930 863 1917 906 1902 888 1864 985')
  p(middle,'1671 1060 1788 1039 1864 985 1965 937 1937 988 2020 949 2020 1175 1668 1141')
  p(near,'1751 1064 1896 1031 1933 1004 1942 1031 2016 972 2016 1172 1513 1165')
  end()
}

// All the timber colors are mixtures of the same two stains and the window light.
const char=mix(ink,sienna,.18),umber=mix(ink,sienna,.36), oak=mix(rail,sienna,.62),
  warm=mix(sienna,amber,.36),edgeLight=mix(amber,ivory,.36),honey=mix(amber,ivory,.61)
function building() {
  group('the-timber-shell')
  const metal=tone(mix(slate,blue,.06),mix(rail,sage,.41)), cap=tone(mix(rail,sage,.63),mix(sage,ivory,.62)),
    fold=tone(rail,mix(pine,blue,.27)), soffit=tone(ink,slate)
  // Black flue with a folded cap and a narrow sunlit rim
  p(fold,'1587 329 1587 217 1645 217 1645 362')
  box(metal,1621,217,24,122)
  box(cap,1587,220,4,112)
  box(soffit,1586,209,61,23)
  for(let i=0;i<3;i++)box(fold,1580,207+i*7,72,3)
  p(fold,'1576 202 1584 194 1646 194 1657 202 1657 209 1576 209')
  p(cap,'1576 202 1584 194 1646 194 1657 202')
  box(metal,1621,202,36,7)
  // Cedar cladding and deep window reveal facing the woods
  const cedar=tone(mix(char,oak,.43),mix(oak,orange,.25)),joint=tone(char,oak)
  p(cedar,'1623 481 1832 560 1832 839 1640 880')
  for(let i=0;i<12;i++){
    let x=1658+i*15.55
    l(joint,2,[x,556,x,878-(x-1656)*.224])
    l(tone(oak,warm),1,[x+2,560,x+2,878-(x-1656)*.224],.4)
  }
  p(soffit,'1642 537 1848 567 1832 696 1653 611',.47)
  if(!day){
    p(orange,'1681 635 1819 630 1822 810 1686 838',.1)
    p(amber,'1696 648 1807 644 1809 806 1696 824',.17)
  }
  p(char,'1697 650 1805 646 1805 801 1697 819')
  p(tone(amber,mix(amber,ivory,.41)),'1707 662 1795 659 1795 790 1707 805')
  p(mix(sienna,amber,.55),'1764 660 1795 659 1795 790 1707 805 1707 795')
  p(honey,'1707 662 1738 661 1707 744')
  p(umber,'1750 655 1757 655 1757 799 1750 800')
  p(warm,'1695 814 1707 805 1795 790 1806 797')
  p(oak,'1695 814 1806 797 1806 805 1695 823')
  p(warm,'1695 823 1806 805 1832 839 1727 861',.35)
  p(umber,'1138 880 1138 531 1396 263 1656 536 1656 880')
  p(oak,'1138 880 1138 562 1163 536 1163 880')
  p(mix(sienna,amber,.29),'1138 880 1138 577 1152 561 1152 813')
  p(joint,'1628 548 1656 571 1656 880 1636 880')
  p(warm,'1628 645 1650 880 1628 880')
  box(oak,1656,610,6,266)
  // The standing seams converge on one vanishing point beyond the frame.
  p(soffit,'1090 531 1396 214 1630 289 1890 558 1890 595 1832 604 1655 604 1396 328 1090 588')
  p(metal,'1396 218 1630 289 1890 558 1702 535')
  p(fold,'1414 225 1608 286 1864 549 1805 545',.4)
  for(let i=1;i<=7;i++){
    const t=i/7,x=1396+234*t,y=218+71*t,u=1702+188*t,v=535+23*t
    l(soffit,3,[x,y,u,v])
    l(fold,1.8,[x+3.8,y+1,u+3.8,v+.6])
  }
  p(soffit,'1396 214 1704 531 1704 579 1396 264 1090 582 1090 531')
  p(fold,'1090 531 1396 214 1630 289 1641 302 1396 231 1090 549')
  p(cap,'1090 531 1396 214 1630 289 1396 224 1090 541')
  p(fold,'1703 531 1891 553 1891 562 1703 541')
  p(soffit,'1699 540 1892 562 1892 578 1699 561')
  p(metal,'1703 551 1892 572 1892 576 1703 555')
  p(joint,'1108 565 1396 264 1687 565 1666 565 1396 288 1128 565')
  p(ink,'1122 565 1396 279 1669 565 1657 583 1396 302 1138 585')
  p(oak,'1141 582 1396 302 1653 580 1637 578 1396 321 1158 578')
  end()
}

function room(){
  group('lamplight')
  // Window clearances are kept free of the pendant and the display.
  clip('great-window','M1163 878V566L1396 315L1629 566V878Z')
  box(mix(amber,sienna,.62),1150,289,500,608)
  p(warm,'1160 571 1396 348 1631 550 1631 890 1160 890')
  p(mix(amber,sienna,.2),'1161 632 1396 392 1632 591 1632 870 1161 870')
  p(amber,'1170 699 1396 447 1622 643 1622 887 1170 887')
  p(edgeLight,'1238 608 1396 447 1541 571 1541 849 1238 849')
  p(honey,'1224 851 1224 616 1312 538 1440 517 1540 763 1540 848')
  p(mix(paper,amber,.22),'1211 832 1211 688 1298 560 1380 552 1514 826')
  p(ivory,'1199 780 1300 577 1342 574 1494 809 1351 833')
  if(!day){
    // The pendant lights the inside of the wall, then the left half of the desk.
    p(orange,'1161 573 1396 324 1630 569 1630 858 1568 816 1451 579 1326 538 1180 693',.18)
    p(paper,'1254 586 1329 586 1462 773 1173 773',.45)
    p(paper,'1266 587 1317 587 1389 745 1207 743',.63)
  }
  // A pair of rafters sits behind the glass.
  p(oak,'1158 611 1396 373 1630 583 1630 590 1396 380 1158 620',.52)
  p(warm,'1164 685 1396 443 1618 629 1618 637 1396 449 1164 692',.53)
  for(let y=335;y<440;y+=19){
    l(mix(sienna,orange,.44),1.75,[1162,y+247,1396,y,1632,y+221],.58)
  }
  p(oak,'1160 858 1232 829 1537 829 1630 857 1630 902 1160 902')
  p(warm,'1162 860 1235 838 1540 838 1629 855 1626 884 1161 884')
  p(amber,'1228 863 1288 835 1460 835 1571 880 1240 880')
  p(oak,'1185 882 1287 856 1448 841 1530 854 1609 880')
  p(mix(amber,sienna,.58),'1163 869 1235 848 1514 870 1602 883 1163 882')
  end()
  end()
}

// Side wall bookcase. Slipcases, a stack on its side and a creeping vine.
function shelf() {
  group('reading-corner')
  clip('recess','M1170 540h75v308h-75Z')
  at(-13,0)
  box(oak,1165,621,77,204)
  box(umber,1166,629,69,192)
  for(let j=0;j<2;j++){
    const bottom=691+j*67
    let x=1176
    const colors=[amber,pine,light,warm,ivory,teal]
    for(let i=0;i<6;i++){
      const w=[8,9,7,10,5,8][i],h=[41,48,48,43,50,39][(i+3*j)%6]
      group('',i===5?`rotate(-10 ${x} ${bottom})`:'')
      box(colors[(i+3*j)%6],x,bottom-h,w,h)
      if(i%2===0)box(umber,x+1,bottom-h+6,w-2,2)
      end()
      x+=w+1.2
    }
    box(warm,1168,bottom,80,6)
    box(oak,1168,bottom+5,80,5)
  }
  for(let i=0;i<3;i++){
    box([warm,amber,pine][i],1180,819-i*12,53,10)
    box(milk,1183,821-i*12,50,5)
  }
  box(oak,1168,611,81,9)
  box(umber,1168,617,81,5)
  box(pine,1175,599,58,6)
  box(umber,1179,593,56,6)
  box(warm,1192,588,42,5)
  end()
  end()
  at(0,13,1)
  p(oak,'1479 572 1622 572 1622 581 1485 581')
  box(umber,1492,580,7,9)
  box(warm,1480,570,141,4)
  p(teal,'1494 548 1533 548 1529 570 1498 570')
  p(mix(pine,ink),'1518 548 1533 548 1529 570 1518 570')
  box(ink,1492,546,43,5)
  stroke(pine,2.2,'M1520 549Q1465 506 1466 578M1518 550Q1492 501 1483 541M1517 549Q1540 516 1559 539')
  for(let [x,y,r] of [[1470,547,70],[1476,533,15],[1466,559,115],[1466,572,56],[1484,540,125],[1498,536,53],[1529,539,24],[1546,532,38],[1516,543,83]]) {
    at(x,y,.87,'',r)
    p(pine,'0 0 -11 -6 -24 2 -12 7')
    p(teal,'0 0 -24 2 -12 7')
    end()
  }
  end()
  end()
}

function pendant() {
  at(-12,1,1,'pendant')
  // Spun metal shade, warm inner lip, flat facets of reflected light.
  box(ink,1300,408,4,147)
  box(umber,1292,545,20,18)
  box(rail,1294,547,9,15)
  path(ivory,'M1289 580h26a13 13 0 0 1 -26 0')
  p(ink,'1256 579 1292 557 1313 557 1350 579 1350 586 1256 586')
  p(rail,'1258 579 1292 557 1308 557 1325 579')
  p(pine,'1268 579 1294 557 1300 557 1286 579')
  box(mix(sienna,orange),1256,584,94,3)
  box(light,1265,584,74,3)
  end()
}

function shipDiagram(){
  // The lifting body, divided canopy, band and three landing feet of the ship on the hill.
  const line=mobile?7:5.5
  p(mix(teal,slate,.62),'-21 -31 -26 -71 -23 -113 -14 -143 -3 -160 4 -164 13 -150 24 -116 27 -69 21 -31 16 -23 -14 -23')
  l(sea,line,'-21 -31 -26 -71 -23 -113 -14 -143 -3 -160 4 -164 13 -150 24 -116 27 -69 21 -31 16 -23 -14 -23 -21 -31')
  for(let s of [-1,1]){
    group('',`scale(${s} 1)`)
    l(sea,line,'25 -78 43 -21 42 -13 22 -31M25 -29 39 -2M29 -2 48 -2')
    end()
  }
  p(amber,'-22 -113 -10 -121 -3 -121 -3 -101 -21 -101M2 -121 10 -121 15 -114 16 -101 2 -101')
  l(amber,8,'-23 -55 24 -55')
  l(sea,line,'0 -42 0 -2M-10 -2 10 -2')
  box(sea,-13,-85,10,13)
}

function monitor(){
  group('flight-deck')
  p(ink,'1381 702 1403 702 1403 725 1440 731 1440 737 1336 737 1336 731 1381 725')
  box(rail,1396,708,6,16)
  box(mix(pine,sea,.46),1338,733,98,2)
  at(1305,612,.88)
  p(ink,'0 6 6 0 192 0 198 6 198 101 192 107 6 107 0 101')
  box(mix(teal,pine),7,6,184,93)
  box(mix(dark,teal,.32),9,8,180,89)
  box(sea,175,101,10,2)
  // Terminal marks only. Bars and indicator lights stay abstract even at full zoom.
  at(63,0)
  box(amber,22,19,38,6)
  box(amber,65,19,25,6)
  for(const [row,width] of [48,39,30].entries()){
    const y=37+row*13
    box(mix(milk,sea,.58),22,y,width,4)
    box(fern,85,y,row===2?23:13,4)
  }
  p(sea,'22 78 26 78 31 83 26 88 22 88 27 83')
  box(milk,38,81,34,4)
  box(amber,78,78,7,10)
  end()
  at(46,89,.44,'flight-profile')
  shipDiagram()
  end()
  end()
  end()
}

function controls(){
  at(158,92,.878,'throttle')
  // A notched quadrant, the shaft and an amber cross grip.
  p(ink,'1280 749 1287 728 1318 728 1325 750 1323 754 1280 754')
  p(rail,'1282 746 1288 731 1316 731 1321 746')
  box(ink,1295,730,11,14)
  for(let i=0;i<3;i++)box(sage,1288-i,732+4*i,4,1.7)
  l(ink,7,'1300 740 1297 713')
  l(sage,2,'1298 737 1295 713')
  at(4,7)
  p(ink,'1275 701 1279 697 1305 697 1310 701 1310 712 1306 716 1279 716 1275 712')
  box(orange,1278,700,29,12)
  box(light,1278,700,28,4)
  box(sienna,1301,703,6,9)
  end()
  end()
  at(292,166,.78,'switches')
  // Two toggles and a guarded launch switch under a raised red cover.
  p(ink,'1333 727 1402 727 1413 748 1413 754 1325 754 1325 747')
  p(rail,'1336 730 1400 730 1407 746 1330 746')
  for(let x of [1344,1363]){
    dot(ink,x,738,6)
    l(milk,4,[x,738,x+3,722])
    box(ink,x-1,719,8,8)
    box(sage,x,720,6,4)
    box(fern,x-4,748,8,2)
  }
  p(ink,'1376 743 1376 721 1380 715 1399 715 1403 720 1403 743')
  p(red,'1379 725 1377 710 1397 710 1402 725')
  p(coral,'1377 710 1397 710 1398 715 1378 715')
  box(sienna,1382,734,15,8)
  box(amber,1382,732,15,5)
  end()
}

function workstation(){
  seed=1414
  group('personal-workstation')
  p(umber,'1215 738 1541 738 1593 750 1593 766 1215 766')
  box(ink,1220,763,358,7)
  box(ink,1537,764,22,89)
  box(umber,1537,767,11,84)
  p(umber,'1232 768 1300 768 1300 843 1279 856 1232 856')
  box(char,1279,765,21,81)
  for(let i=0;i<3;i++){
    box(oak,1233,769+i*29,44,26)
    box(ink,1249,772+i*29,13,3)
  }
  box(warm,1210,736,375,19)
  box(oak,1209,753,381,10)
  box(umber,1209,753,381,3)
  p(edgeLight,'1226 736 1511 736 1548 752 1217 752')
  plant()
  monitor()
  // Leave the keys within reach, to the right of the throttle.
  p(ink,'1401 742 1518 742 1529 751 1526 755 1395 755 1393 751')
  for(let i=0;i<12;i++)box(i===0?amber:i===11?sea:sage,1399+i*10,746,8,4)
  at(-3,0)
  stroke(ink,5,'M1256 724H1245Q1236 736 1247 740H1256')
  p(ink,'1251 715 1281 715 1281 742 1277 748 1256 748 1251 744')
  box(teal,1255,719,22,22)
  box(sea,1256,719,5,21)
  p(honey,'1260 710 1253 702 1262 683 1259 701M1270 702 1267 690 1277 675')

  end()
  controls()
  end()
}

function plant() {
  at(3,0,1,'leaf-and-pot')
  // A rubber plant turns to the light at the side of the desk.
  for(const [x,y,r,scale] of [[1572,653,-18,.86],[1584,674,23,.84],[1561,686,-48,.93],[1581,699,54,.655],[1570,708,-57,.64]]){
    l(pine,3,[1574,730,x,y])
    at(x,y,scale,'',r)
    p(mix(ink,teal,.53),'0 6 -12 -16 -10 -44 3 -65 13 -39 11 -22')
    p(teal,'0 6 3 -65 13 -39 11 -22')
    p(pine,'1 -2 3 -65 -2 -25')
    end()
  }
  p(umber,'1548 702 1598 702 1591 747 1556 747')
  p(warm,'1548 702 1573 702 1573 747 1556 747')
  p(oak,'1573 703 1587 703 1582 747 1573 747')
  box(oak,1547,702,53,7)
  box(umber,1571,702,29,7)
  box(honey,1547,702,27,2)
  end()
}
// A compact tower stands clear of the right-hand desk leg. Two intake fans
// sit behind smoked glass. Only the edges of their rings pick up color.
function tower(){
  at(1493,773,1,'computer-tower')
  p(oak,'-18 85 12 75 54 75 66 82 42 86')
  box(ink,3,77,7,6)
  box(ink,32,77,7,6)
  p(ink,'0 2 3 0 52 0 54 2 54 74 42 79 3 79 0 76')
  p(rail,'41 2 53 1 53 72 41 77')
  p(slate,'43 11 51 8 51 67 43 71')
  p(mix(rail,pine),'41 2 53 1 53 6 41 7')
  for(let i=0;i<4;i++)l(ink,1.3,[44,49+i*5,51,47+i*5])
  box(dark,3,3,35,73)
  box(rail,4,3,33,8)
  dot(sea,10,7,1.9)
  box(ink,19,6,6,2)
  box(ink,28,6,6,2)
  for(const y of [28,59]){
    at(20.5,y)
    dot(ink,0,0,15.5)
    dot(rail,0,0,12.5)
    for(let i=0;i<7;i++){
      group('',`rotate(${i*360/7})`)
      p(slate,'-1 -3 -8 -7 -5 -11 0 -11 2 -3')
      end()
    }
    dot(ink,0,0,4)
    dot(rail,0,0,2.5)
    const hues=[blush,amber,fern,sea,blue,mix(blue,blush)]
    group('','rotate(-35)',.82)
    for(let i=0;i<6;i++){
      group('',`rotate(${i*60})`)
      stroke(hues[i],2.6,'M0 -13 A13 13 0 0 1 11.3 -6.4')
      end()
    }
    end()
    end()
  }
  p(blue,'3 13 19 13 4 54 3 54',.06)
  end()
}

function chair() {
  at(66,79,.914,'swivel-chair')
  const mesh=mix(rail,pine,.45)
  p(oak,'1397 861 1455 846 1591 858 1565 867 1487 857')
  for(const [x,y]of [[1440,843],[1532,843],[1422,855],[1484,858],[1540,855]]){
    l(ink,7,[1483,831,x,y-4,x,y])
    dot(ink,x,y,5.5)
    dot(rail,x,y,2.5)
  }
  box(ink,1474,798,16,38)
  box(pine,1474,807,4,16)
  box(ink,1451,798,57,12)
  l(ink,7,'1485 800 1471 764 1442 764')
  box(slate,1433,759,44,7)
  p(ink,'1467 797 1480 785 1491 726 1503 715 1545 715 1553 724 1546 771 1536 799 1526 804 1444 804')
  p(rail,'1483 786 1498 726 1505 720 1542 720 1534 768 1525 786')
  p(mesh,'1488 774 1498 726 1505 720 1542 720 1539 731 1511 731 1504 741 1498 770')
  p(slate,'1494 756 1538 740 1531 771 1488 774')
  p(ink,'1423 790 1435 782 1526 782 1536 793 1529 805 1437 805')
  p(rail,'1423 789 1435 781 1523 781 1533 792 1527 799 1434 799')
  p(mesh,'1423 789 1435 781 1523 781 1527 785')
  l(ink,6,'1517 801 1504 766 1473 766')
  box(ink,1462,759,52,9)
  box(mesh,1464,759,47,3)
  end()
}

function glass() {
  group('glints')
  // Glass highlights stay behind the display.
  clip('sky-in-glass','M1163 878V566L1396 315L1629 566V878Z')
  p(ivory,'1160 533 1376 318 1389 336 1271 612 1155 704',.13)
  p(ivory,'1160 753 1323 601 1253 711 1160 796',.1)
  p(paper,'1448 312 1530 390 1614 684 1519 488',.12)
  p(paper,'1507 456 1541 515 1629 795 1629 836',.16)
  p(ivory,'1192 879 1218 782 1231 777 1214 879',.17)
  end()
  end()
}
function glazing() {
  group('window-and-transom')
  clip('front-frame','M1163 878V566L1396 315L1629 566V878Z')
  p(mix(rail,sienna),'1160 566 1396 313 1632 566 1632 585 1396 334 1160 585')
  box(umber,1388,314,16,207)
  box(oak,1402,323,3,182)
  for(let x of [1290,1502]){
    box(umber,x-3,390,6,115)
    box(oak,x+3,390,2,115)
  }
  for(let x of [1224,1554]){
    box(umber,x-5,447,11,432)
    box(oak,x+6,447,3,432)
    box(warm,x+9,537,1,337)
  }
  box(umber,1163,501,470,16)
  box(oak,1163,516,470,4)
  box(warm,1163,520,470,2)
  box(char,1163,865,470,14)
  box(warm,1168,865,462,2)
  end()
  box(char,1160,556,14,324)
  box(oak,1174,556,3,314)
  box(char,1616,558,15,322)
  box(oak,1614,558,3,310)
  p(char,'1157 558 1396 305 1632 558 1617 569 1396 331 1174 569')
  end()
}

function footing(){
  seed=662
  group('masonry')
  // The front sill is just one course of granite above the meadow.
  const side=tone(mix(slate,pine,.46),mix(pine,sage,.58)),cap=tone(mix(rail,sage,.31),mix(sage,pearl,.55))
  p(ink,'823 962 1658 960 1866 893 1866 935 1660 1008 823 1011')
  let x=825
  for(let i=0;x<1657;i++){
    let w=Math.min(1657-x,rand(50,97)),y=rand(981,986)
    p(i%3?side:rail,[x,y+4,x+5,y,x+w-4,y,x+w-2,1000,x+w-6,1007,x,1007])
    p(cap,[x,y+5,x+5,y,x+w-4,y,x+w-3,y+4,x+9,y+4,x+3,1003])
    x+=w
  }
  for(let j=0;j<5;j++){
    const a=1660+j*41,b=983-j*14.7
    p(j%3?rail:side,[a,b,a+37,b-14,a+38,b+5,a,b+21])
  }
  end()
}

// At night the lights overlap in several planes of flat color. The frame
// breaks the light into three fans with a sharp shadow down each joint.
function windowLight() {
  group('evening-spill')
  const straw=mix(gold,amber,.65), fire=mix(amber,sienna,.36)
  // Left pane, center pane and the grazing light to the right of the path.
  p(amber,'941 993 1018 996 812 1123 695 1111',.18)
  p(orange,'970 996 1023 994 893 1071 781 1081',.29)
  p(orange,'1056 996 1401 990 1192 1200 756 1200',.23)
  p(mix(sienna,orange,.6),'1066 996 1406 989 1283 1108 868 1119',.43)
  p(straw,'1072 999 1385 995 1293 1082 940 1068',.36)
  p(light,'1115 998 1379 996 1311 1047 1033 1049',.32)
  p(fire,'1432 997 1547 996 1441 1141 1261 1146',.47)
  p(straw,'1444 999 1537 997 1476 1086 1331 1106',.45)
  p(amber,'1578 998 1649 993 1607 1083 1499 1114',.46)
  p(light,'1584 998 1640 995 1621 1032 1549 1044',.4)
  // Window bars, the edge of the tread, a broad wedge left by the outdoor chair.
  p(ink,'854 1002 932 995 763 1114 636 1100',.29)
  p(char,'1017 997 1059 997 837 1143 774 1136',.46)
  p(umber,'1397 1000 1438 997 1275 1145 1202 1154',.49)
  p(char,'1541 996 1579 995 1492 1114 1444 1109',.36)
  p(char,'1078 999 1406 999 1387 1014 1056 1011',.61)
  // The side window sends a narrower shaft across the granite and grass.
  p(amber,'1850 921 1916 897 2020 956 2020 1020 1948 1009',.21)
  p(orange,'1854 920 1911 909 2017 968 1964 985',.44)
  p(ink,'1872 917 1880 914 2000 990 1980 989',.37)
  end()
}

function pathToPorch(){
  seed=1530
  group('garden')
  const dim=tone(mix(ink,pine,.45),mix(pine,fern,.3)),grass=tone(mix(pine,slate,.55),mix(pine,fern,.67)),
    cool=tone(mix(rail,blue,.18),mix(pine,sage,.74)),olive=tone(mix(pine,orange,.2),mix(fern,gold,.5)),
    dry=tone(mix(fern,orange,.49),mix(fern,light,.52)),sun=tone(mix(orange,light,.42),mix(milk,light,.63)),
    earth=tone(mix(rail,oak,.57),mix(oak,sage,.66)),moss=tone(mix(pine,ink,.47),mix(pine,teal,.52))
  // The irregular ground overlaps the masonry. Keep all four corners planted.
  p(dim,'564 1068 650 1036 780 985 871 996 967 999 1024 992 1171 1005 1360 997 1526 1004 1631 997 1767 949 1849 930 2009 930 2020 1220 740 1220')
  p(grass,'395 1099 641 1027 774 976 861 998 980 996 890 1011 997 1019 1138 1014 1164 1104 1021 1101 975 1145 682 1127')
  p(moss,'1470 1020 1640 995 1707 969 1822 940 1917 922 1954 882 2010 923 2010 1209 1473 1196 1407 1138 1620 1091')
  p(grass,'1465 1106 1543 1060 1668 1036 1740 1012 1834 1011 1905 990 1684 1096 1414 1168')
  p(moss,'574 1039 709 1008 766 1030 807 1034 671 1059 642 1091 490 1095')
  p(dim,'561 1109 738 1047 860 1040 910 1035 815 1104 721 1096 613 1136')
  // Light fans through the open gable. Two dark wedges continue the frame shadows.
  p(olive,'782 1085 1017 997 1619 997 1569 1097 1435 1089 1326 1168 958 1173 881 1141')
  p(dry,'883 1093 1034 1002 1557 998 1484 1064 1353 1099 1126 1083 983 1125')
  p(tone(mix(gold,orange,.48),light),'986 1051 1082 997 1533 997 1468 1041 1279 1080 1226 1050 1117 1068')
  p(grass,'790 1127 932 1060 1026 1056 1102 1084 1119 1138 979 1162 825 1167')
  p(dim,'1412 1001 1440 997 1342 1086 1247 1113')
  p(grass,'1534 999 1548 995 1504 1096 1456 1119')
  p(dim,'864 1108 919 1065 1041 998 1059 999 966 1074')
  // A worn, gently bending track of flat, jointed stones from the door.
  p(earth,'803 1186 917 1122 1047 1088 1102 1042 1165 999 1369 1001 1324 1050 1277 1115 1190 1150 1139 1190')
  const flags=[
    ['1103 1018 1146 999 1353 999 1367 1008 1342 1027 1121 1031',sun],
    ['1070 1058 1105 1033 1198 1032 1230 1061 1120 1075 1068 1066',mix(gold,amber,.6)],
    ['1212 1032 1340 1029 1302 1067 1243 1064',honey],
    ['1003 1103 1059 1072 1103 1080 1229 1068 1274 1078 1232 1108 1083 1127 1011 1116',tone(mix(gold,warm,.28),mix(gold,milk,.43))],
    ['905 1153 991 1113 1070 1135 1002 1179 884 1182',tone(mix(oak,sage,.45),mix(sage,gold,.26))],
    ['1013 1179 1084 1134 1214 1117 1165 1163 1146 1186 1053 1191',tone(mix(gold,pine,.64),mix(sage,gold,.6))]
  ]
  for(let [face,hue] of flags){
    at(0,6)
    p(mix(oak,ink,.38),face)
    end()
    p(hue,face)
  }
  p(honey,'1103 1018 1146 999 1353 999 1330 1008 1160 1005 1121 1031')
  p(edgeLight,'1105 1033 1198 1032 1139 1039 1070 1058')
  p(sun,'1061 1072 1103 1080 1229 1068 1274 1078 1153 1082 1084 1092 1003 1103')
  p(mix(rail,oak,.52),'1232 1108 1083 1127 1011 1116 1003 1104 1059 1112 1154 1118 1257 1090',.52)
  if(!day){
    windowLight()
    // Shadow stays in the joints between the flagstones.
    p(umber,'1103 1018 1121 1030 1328 1027 1196 1034 1122 1035M1198 1032 1212 1032 1243 1063 1302 1067 1231 1067M1068 1066 1120 1075 1220 1064 1123 1080M1365 1009 1300 1067 1341 1025',.64)
  }
  // One shallow threshold. Shadow on the vertical face, warmth on the tread.
  p(umber,'1078 981 1400 981 1400 1002 1078 1002')
  p(oak,'1400 981 1458 962 1458 981 1400 1002')
  p(warm,'1078 981 1146 960 1458 960 1400 981')
  p(edgeLight,'1093 979 1149 960 1443 960 1392 979')
  p(honey,'1173 978 1222 960 1355 960 1310 978')
  l(warm,3,'1078 981 1400 981')
  // Small ledges, field stones and their cast shadows.
  for(let [x,y,w,h] of [[719,1014,118,55],[813,1018,73,29],[682,1044,72,41],[871,1068,68,28],[909,1072,49,19],[1507,1079,84,33],[1569,1060,99,50],[1627,1021,129,59],[1744,987,76,38],[1801,958,146,61],[1368,1136,108,36],[1329,1151,53,30]]){
    p(moss,[x-w*.67,y+h*.38,x+w*.38,y-h*.49,x+w,y-h*.09,x+w*.23,y+h*.27])
    const lit=(x>835&&x<1650)||(!day&&x>1790)
    stone(x,y,w,h,lit?sun:cool,lit?earth:dim,moss)
  }
  for(const [x,y,h] of [[471,1073,44],[510,1082,32],[588,1041,48],[668,1044,62],[745,1018,39],[809,987,83],[831,994,47],[862,1007,20],[888,1006,53],[906,1009,25],[969,999,39],[1026,1008,19],[1055,1006,24],[979,1031,21],[887,1039,33],[942,1079,21],[983,1069,33],[1010,1082,19],[773,1083,51],[825,1088,35],[905,1108,27],[1416,1006,25],[1478,1033,23],[1550,1006,36],[1587,1016,72],[1610,1016,54],[1675,986,56],[1754,969,78],[1811,944,40],[1912,922,84],[1971,906,49],[1629,1070,47],[1660,1088,35],[1725,1031,63],[1876,1022,33],[1271,1099,35],[1332,1067,45],[1410,1105,74],[1431,1099,49],[1478,1087,37],[1340,1158,31],[1214,1150,18],[897,1157,42],[821,1172,30]]){
    const lit=(x>842&&x<1610)||(!day&&x>1790&&y<1000)
    if(lit)p(earth,[x-h*1.48,y+h*.33,x-h*.13,y-h*.08,x+h*.42,y,x+h*.03,y+h*.22],.52)
    tuft(x,y,h,lit?mix(dim,olive,.35):moss,lit?sun:grass,h>45?9:6)
  }
  end()
}

function flooring(){
  group('cedar-deck')
  const shade=tone(mix(slate,rail,.57),mix(pine,sage,.43)),lit=tone(oak,mix(oak,amber,.44)),
    trim=tone(mix(rail,sage,.42),mix(pine,milk,.7))
  p(ink,'810 953 1667 953 1875 882 1875 912 1668 987 810 987')
  box(tone(mix(ink,rail,.4),rail),812,957,855,20)
  p(rail,'1667 957 1875 882 1875 895 1667 971')
  p(shade,'810 956 965 870 1624 846 1831 837 1875 882 1667 956')
  p(lit,'810 956 1027 878 1657 878 1667 956')
  p(warm,'873 956 1114 878 1637 878 1660 956')
  p(edgeLight,'970 956 1163 878 1629 878 1654 956')
  p(honey,'1076 956 1237 878 1516 878 1514 956')
  // The narrow mullions cast longer shadows than the chair.
  p(oak,'914 956 1149 878 1176 878 970 956')
  p(mix(sienna,amber,.28),'1056 956 1229 878 1242 878 1082 956M1442 956 1548 878 1564 878 1470 956M1582 956 1615 878 1632 878 1614 956')
  p(warm,'1126 956 1289 878 1307 878 1187 956M1334 956 1436 878 1441 878 1353 956',.51)
  p(oak,'1656 878 1831 837 1875 882 1842 894 1795 869 1751 863 1685 878')
  p(warm,'1727 861 1831 837 1875 882 1839 896')
  p(amber,'1740 859 1796 846 1865 886 1846 893',.55)
  const boards=[[878,955,1655],[890,934,1657],[904,908,1659],[920,881,1662],[938,848,1665],[955,810,1667]]
  for(let [y,a,b]of boards){
    l(umber,2.9,[a,y,b,y],.84)
    l(tone(orange,milk),1.5,[Math.max(a,1143-(y-878)*2.9),y+1.8,b-15,y+1.8],.75)
  }
  for(let [x,y,dx,dy]of [[1132,878,-36,12],[1494,890,-13,14],[1402,920,-23,18],[1603,938,-11,18],[949,920,-45,18]])l(oak,1.4,[x,y,x+dx,y+dy],.8)
  if(!day){
    p(ivory,'1216 879 1426 879 1327 951 1084 951',.36)
    p(amber,'1441 880 1546 880 1443 951 1347 951',.38)
    p(light,'1743 858 1771 851 1848 891 1836 896',.84)
    p(amber,'1778 848 1828 839 1872 880 1855 888',.76)
  }
  // Down the shadow side of the verandah.
  for(let i=0;i<6;i++){
    const t=i/5
    l(ink,2,[1656+175*t,879-42*t,1667+208*t,956-74*t],.53)
  }
  box(lit,810,951,857,8)
  box(warm,978,951,680,6)
  box(amber,1084,951,535,3)
  p(trim,'1667 956 1875 882 1875 887 1667 961')
  box(ink,810,977,857,9)
  for(let x of [846,1019,1196,1380,1572]){dot(ink,x,966,3);dot(trim,x,965,1.7)}
  end()
}

function railing() {
  group('balustrade')
  const shade=tone(ink,slate),railTop=tone(mix(sage,rail,.46),sage)
  for(let [x,y,h] of [[812,954,129],[882,915,113],[958,875,95],[1050,873,93],[1133,876,97]]){
    box(shade,x,y-h,13,h)
    box(rail,x+11,y-h,3,h)
    box(rail,x-2,y-9,17,6)
  }
  p(shade,'810 826 957 774 1139 774 1139 785 961 785 810 841')
  p(railTop,'810 826 957 774 1139 774 1139 778 959 778 810 830')
  p(warm,'995 774 1139 774 1139 778 1057 778')
  for(let t of [.34,.66]){
    let a=830+122*t,b=778+95*t
    l(shade,6,[816,a,965,b,1139,b])
  }
  end()
}

function outsideSeat(){
  group('porch-chair')
  const surface=tone(mix(rail,oak,.22),mix(oak,orange,.48)),edging=tone(orange,light),shadow=tone(ink,mix(slate,oak,.4))
  p(oak,'968 934 1025 918 1107 913 1139 925 1062 941 1016 935 974 940')
  p(shadow,'985 899 1000 822 1013 822 999 899')
  p(umber,'1077 896 1111 749 1124 749 1093 896')
  p(umber,'1020 842 1032 800 1046 800 1039 839')
  p(surface,'1025 791 1127 791 1127 802 1025 802')
  p(ink,'1071 841 1105 752 1120 753 1140 760 1113 847 1070 850')
  // Slanted slats and low flat arms
  p(surface,'1083 847 1111 749 1141 754 1112 852')
  p(edging,'1111 749 1141 754 1139 759 1110 754')
  for(let i=1;i<=4;i++){
    let y=749+i*17,x=1111-i*5
    l(ink,3,[x,y,x+28,y+5])
  }
  p(shadow,'972 839 1003 822 1117 823 1109 856 987 851')
  p(edging,'972 839 1003 822 1117 823 1106 841')
  p(surface,'972 839 1003 822 1108 823 1081 839')
  p(shadow,'988 842 1007 842 979 921 962 921M1075 847 1094 843 1130 920 1112 920')
  p(edging,'1094 843 1101 843 1135 920 1130 920')
  p(shadow,'982 862 1100 878 1108 893 978 875')
  p(umber,'989 864 1054 873 1087 854 1099 860 1059 882 984 869')
  p(shadow,'991 836 997 803 1008 803 1004 838M1084 853 1100 801 1112 801 1098 853')
  p(rail,'984 799 1121 799 1121 810 984 810')
  p(edging,'984 799 1006 795 1122 795 1121 800')
  end()
}

function foreground(){
  group('near-grass')
  seed=64
  const rock=tone(mix(ink,slate,.56),mix(pine,teal,.34)),slope=tone(mix(rail,teal,.22),mix(rail,sage,.59)),deep=tone(ink,mix(ink,pine,.69))
  const page=tone(slate,paper)
  p(slope,'-10 975 78 1026 188 1043 302 1100 586 1144 805 1194 -10 1231')
  p(rock,'-10 987 178 1071 363 1101 529 1143 839 1187 848 1242 -10 1262')
  if(!mobile){
    for(let [x,y,h] of [[25,1103,263],[73,1076,128],[109,1082,166],[154,1091,82],[187,1110,119],[262,1131,182],[309,1126,154],[361,1149,108],[409,1151,56]]){
      fir(x,y,h,deep,rock,1.15)
    }
    grove(196,442,x=>1104+(x-203)*.23,38,82,deep)
  }
  p(deep,'-10 1018 154 1061 348 1133 423 1122 621 1161 666 1148 729 1175 1000 1191 1135 1173 1314 1187 1563 1158 1724 1152 1881 1104 2010 994 2010 1270 -10 1270')
  for(let [x,y,w,h] of [[115,1102,120,53],[247,1135,94,34],[335,1144,128,33],[399,1144,137,19],[606,1169,73,27],[1494,1175,137,23],[1649,1155,172,36],[1740,1137,168,54],[1836,1110,170,80],[1914,1080,150,97]]){
    stone(x,y,w,h,slope,rock,deep)
  }
  for(let [x,y,h]of [[47,1064,60],[198,1104,33],[444,1144,41],[473,1150,23],[596,1161,83],[677,1168,35],[781,1184,30],[865,1188,18],[1515,1174,20],[1668,1152,37],[1753,1131,72],[1832,1112,42],[1863,1105,62],[1985,1051,98]]){
    for(let j=0;j<9;j++){
      let t=rand(-.98,.98),w=rand(.05,.18)*h
      p(j%4?deep:rock,[x+t*h*.3-w,y,x+t*h,y-rand(.33,.84)*h,x+t*h*.3+w*.26,y])
    }
  }
  // The cut returns to exactly the surrounding page at both sizes.
  p(page,'-10 1049 197 1117 395 1155 568 1163 720 1181 986 1190 1211 1183 1466 1177 1701 1150 1889 1109 2010 1068 2010 1500 -10 1500')
  end()
}

function clearing(){
  svg=''
  quietSky()
  hills()
  meadow()
  launchSite()
  evergreenSlope()
  footing()
  flooring()
  railing()
  building()
  room()
  svg+='<g clip-path="url(#great-window)">'
  shelf()
  glass()
  pendant()
  workstation()
  tower()
  chair()
  end()
  glazing()
  outsideSeat()
  pathToPorch()
  foreground()
  const bounds=mobile?'668 -52 1300 1252':'0 0 2000 1200'
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="${bounds}">\n${svg}</svg>\n`
}

for(day of [false,true]){
  for(mobile of [false,true]){
    const file='cabin-'+(day?'day':'dawn')+(mobile?'-phone':'')
    const name=fileURLToPath(new URL('../src/assets/art/'+file, import.meta.url))
    const vector=clearing()
    writeFileSync(name+'.svg',vector)
    console.log(file,vector.length,'bytes')
  }
}
