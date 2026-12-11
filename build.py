import sys,struct,subprocess
DISP={' ':0,'-':0x2A,'=':0x2B,';':0x2C,'/':0x2D,'.':0x2E,',':0x2F,':':0x4F,'?':0x49,
      '<':0x51,'>':0x57,'[':0x52,']':0x54,'@':0x55,'!':0x61,'(':0x68,')':0x69,
      '#':0x63, '*':0x6B, '+':0x6A}
for i in range(26): DISP[chr(65+i)]=1+i
for i in range(10): DISP[str(i)]=0x20+i
SPECIAL={'{W}':0x43,'{B}':0x48,'{G}':0x47,'{M}':0x55,'{.}':0x2E}
def enc(s):
    out=[];i=0
    while i<len(s):
        if s[i]=='{':
            j=s.index('}',i);out.append(SPECIAL[s[i:j+1]]);i=j+1
        else: out.append(DISP[s[i]]);i+=1
    return out
def msgs(name,items):
    L=[name+':']
    for r,c,s in items:
        L.append(f'\tDW\tVRAM+{r*40+c}')
        L.append('\tDB\t'+','.join(f'{b:03X}H' for b in enc(s))+',0FFH')
    L.append('\tDW\t0');return L
def center(r,s):
    n=len(enc(s));return (r,(40-n)//2,s)
stages=[t for t in open('stages.txt').read().split(';\n') if t.strip()]
L=[f'NUMLV\tEQU\t{len(stages)}','LVTBL:']+[f'\tDW\tSTG{i}' for i in range(len(stages))]
for i,t in enumerate(stages):
    rows=t.rstrip('\n').split('\n');w=max(map(len,rows))
    L.append(f'STG{i}:\tDB\t{w},{len(rows)}')
    for r in rows: L.append('\tDB\t"'+r.ljust(w)+'"')
L+=msgs('TTLMSG',[
 center(1,'{W}'*24),
 (2,8,'{W}'+' '*22+'{W}'),
 (3,8,'{W}'+'   H  A  K  O  Y  A   '+'{W}'),
 (4,8,'{W}'+' '*22+'{W}'),
 (5,8,'{W}'+'  BOX PUSHING PUZZLE  '+'{W}'),
 (6,8,'{W}'+' '*22+'{W}'),
 center(7,'{W}'*24),
 (14,5,'YOU'),(14,14,'BOX'),(14,22,'GOAL'),(14,31,'DONE'),
 center(17,'MOVE : CURSOR / 8 2 4 6 / WASD'),
 center(18,'U:UNDO  R:RETRY  N/P:STAGE  Q:TITLE'),
 center(20,'COURSE  1:EASY  2:NORMAL  3:HARD'),
 center(21,'PUSH 1, 2 OR 3'),
 center(23,'(C) 2026  30 STAGES'),
])
def sprl(name,items):
    out=[name+':']+[f'\tDW\tVRAM+{r*40+c},{sp}' for r,c,sp in items]+['\tDW\t0'];return out
L+=sprl('TTLSPR',[(10,5,'S_MAN'),(10,14,'S_BOX'),(10,23,'S_GOAL'),(10,32,'S_BOXG')])
L+=sprl('ENDSPR',[(13,10,'S_MAN'),(13,15,'S_BOXG'),(13,19,'S_BOXG'),(13,23,'S_BOXG'),(13,27,'S_BOXG')])
L+=msgs('GAMMSG',[(0,7,'STAGE 00   MOVES 0000   LEFT 00'),
 (24,0,'MOVE:CURSOR/8246 U:UNDO R:RETRY Q:QUIT')])
L+=msgs('CLRMSG',[center(11,'STAGE CLEAR!'),(13,15,'MOVES')])
L+=msgs('CRSMSG',[(8,17,'COURSE CLEAR!'),(18,8,'NEXT :        COURSE'),center(21,'PUSH ANY KEY')])
L+=['CRSTBL:']+['\tDB\t'+','.join(f'{b:03X}H' for b in enc(n)) for n in ('EASY  ','NORMAL','HARD  ')]
L+=msgs('KEYMSG',[center(23,'PUSH ANY KEY')])
L+=msgs('ENDMSG',[center(8,'CONGRATULATIONS!'),center(10,'ALL 30 STAGES CLEARED.'),center(18,'PUSH ANY KEY')])
open('data.inc','w').write('\n'.join(L)+'\n')
r=subprocess.run(['pasmo','-v','hakoya.asm','hakoya.bin','hakoya.sym'],capture_output=True,text=True)
print(r.stdout[-300:],r.stderr)
if r.returncode: sys.exit(1)
data=open('hakoya.bin','rb').read()
name=b'HAKOYA'
hdr=bytes([1])+name+b'\x0d'*(17-len(name))+struct.pack('<HHH',len(data),0x1200,0x1200)
hdr=hdr.ljust(128,b'\0')
open('HAKOYA.mzt','wb').write(hdr+data)
print('size',len(data),hex(0x1200+len(data)))
