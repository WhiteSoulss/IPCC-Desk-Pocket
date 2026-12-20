"""Regression test for object-header overlap in our linked arm64 executable.
Checks the layout emitted by the pinned linker with offset chained fixups.
Pass --emulate with Unicorn 2.x to run the three real scalar setters/getters.
"""
import sys, struct, zipfile
from pathlib import Path

def require(ok,msg):
    if not ok:
        raise ValueError(msg)

def read_classes(exe):
    def read(f,at):return struct.unpack_from('<'+f,exe,at)
    # Our binary is a single arm64 slice using offset-based chained fixups.
    def offset(raw):
        require(raw>>63==0,'unexpected imported pointer')
        v=raw&0xffffffff
        require(0<v<len(exe),'expected mapped local pointer')
        return v
    def string(p):
        i=offset(p)
        return exe[i:exe.index(b'\x00',i)].decode()
    header=read('8I',0)
    require(header[:2]==(0xfeedfacf,0x100000c),'expected an arm64 Mach-O')
    pos=32
    table=None
    for _ in range(header[4]):
        cmd,size=read('II',pos)
        if cmd==0x19:
            for j in range(read('I',pos+64)[0]):
                name,seg,addr,n,fo=read('16s16s2QI',pos+72+80*j)
                if name.rstrip(b'\0')==b'__objc_classlist':
                    table=(fo,n)
        pos+=size
    require(table and table[1]%8==0,'Objective-C class list missing')
    result={}
    for p in read(str(table[1]//8)+'Q',table[0]):
        ro=offset(read('Q',offset(p)+32)[0])&~7
        flags,start,size,_,layout,name,base,protocol,ivars,weak,props=read('4I7Q',ro)
        fields,methods={},{}
        name=string(name)
        if ivars:
            k=offset(ivars)
            stride,count=read('II',k)
            require(stride==32 and count<128,'unexpected field layout')
            for i in range(count):
                slot,key,t,alignment,width=read('3Q2I',k+8+stride*i)
                fields[string(key)]=(read('I',offset(slot))[0],width)
        if base and name=='IPCCDeskReadStatus':
            k=offset(base)
            stride,count=read('II',k)
            require(stride==24 and count<64,'unexpected method list format')
            for i in range(count):
                sel,ty,imp=read('3Q',k+8+stride*i)
                methods[string(sel)]=offset(imp)
        result[name]=(start,size,fields,methods)
    return result

def check_layout(exe):
    classes=read_classes(exe)
    require(set(classes)>={'IPCCDeskReadStatus','Screen','TripArea','DeskScene','DeskApp'},'required classes missing')
    for name,(start,size,fields,_) in classes.items():
        if not fields:continue
        require(start>=8,f'{name} begins at byte {start} inside the object header')
        end=start
        for field,(pos,width) in sorted(fields.items(),key=lambda item:item[1][0]):
            require(pos>=end and width>0 and pos+width<=size,f'overlap or overflow in {name}.{field}')
            end=pos+width
    _,size,fields,methods=classes['IPCCDeskReadStatus']
    require(size==48 and fields=={'_submitted':(8,1),'_carrier':(12,4),'_profile':(16,4),'_note':(24,8),'_line':(32,8),'_finger':(40,8)},'unexpected status layout')
    # Check the actual STR W2 / STRB W2 with base X0. Do not rely solely on metadata.
    for name,code in [('setProfile:',0xb9001002),('setCarrier:',0xb9000c02),('setSubmitted:',0x39002002)]:
        require(struct.unpack_from('<II',exe,methods[name])==(code,0xd65f03c0),'unsafe or changed setter: '+name)
    print('PASS linked object layouts and scalar stores at offsets 8, 12 and 16')

def emulate(exe):
    import unicorn as uc
    from unicorn.arm64_const import UC_ARM64_REG_X0,UC_ARM64_REG_X2,UC_ARM64_REG_LR,UC_ARM64_REG_PC
    status=read_classes(exe)['IPCCDeskReadStatus']
    methods=status[3]
    base=1<<32
    m=uc.Uc(uc.UC_ARCH_ARM64,uc.UC_MODE_ARM)
    m.mem_map(base,0x1000000)
    m.mem_write(base,exe)
    obj,stop=base+0xef0000,base+0xfc0000
    def call(sel,arg=0):
        m.reg_write(UC_ARM64_REG_X0,obj)
        m.reg_write(UC_ARM64_REG_X2,arg)
        m.reg_write(UC_ARM64_REG_LR,stop)
        m.emu_start(base+methods[sel],stop,count=12)
        require(m.reg_read(UC_ARM64_REG_PC)==stop,'accessor did not return')
        return m.reg_read(UC_ARM64_REG_X0)
    expected=bytearray(range(48))
    m.mem_write(obj,bytes(expected))
    for setter,getter,pos,values,fmt in [
        ('setProfile:','profile',16,[1,23,0],'I'),
        ('setCarrier:','carrier',12,[1,2,0],'I'),
        ('setSubmitted:','submitted',8,[1,0],'B')]:
        for v in values:
            call(setter,v)
            struct.pack_into('<'+fmt,expected,pos,v)
            require(call(getter)==v and m.mem_read(obj,48)==expected,'object overwritten by '+setter)
    print('PASS emulated ARM64 setters and getters with header and neighboring fields intact')

if __name__=='__main__':
    with zipfile.ZipFile(Path(sys.argv[1])) as inp:
        binary=inp.read('Payload/IPCCDesk.app/IPCCDesk')
    if '--emulate' in sys.argv:emulate(binary)
    check_layout(binary)
