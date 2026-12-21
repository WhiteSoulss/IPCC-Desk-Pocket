"""Source-level checks for the two read-only actions. Not a simulation of UIKit."""
from pathlib import Path
src=Path(__file__).resolve().parent/'src'
d=(src/'Device.m').read_text()
m=(src/'Main.m').read_text()
probe=d[d.index('static int checkNetwork('):d.index('IPCCDeskReadStatus *runDesk(')]
for word in ('readKey(', 'idevice_', 'lockdownd_', 'transfer(', 'installation_proxy_', 'afc_', 'savePair('):
    assert word not in probe,word
assert 'deskCheckWG(' in probe
read=d[d.index('IPCCDeskReadStatus *runDesk('):]
ordered=['checkNetwork(s,active)','record=useRP?deskRPRecord():(alternate?deskAltRecord():readKey())', 'deskPairGuard(record)', 'deskLogin(&login', 'identity(ld,s)', 'if(!target)return s;', 'transfer(pair,ld']
assert [read.index(w) for w in ordered]==sorted(read.index(w) for w in ordered)
assert read.count('transfer(')==1
assert '[self run:0 automatic:NO probe:NO]' in m
assert 'if(probeOnly&&(t||automatic))return;' in m
assert 'probeOnly?checkOnly(active):runDesk(' in m
assert 'startLocalService()' not in m and 'dispatch_sync(' not in m
assert 'sceneWillResignActive:' in m and 'pocketCurrent(self->epoch,start,elapsed)' in m
fg=m[m.index('- (void)foreground{'):m.index('- (void)resign{')]
assert '[self read]' not in fg and 'if(!interrupted)[self autoCheck]' in fg
trace=(src/'Trace.m').read_text()
assert 'length:2' in trace and 'atomically:YES' in trace
assert 'pocketResetAutomation(interrupted,' in m and '[defs setBool:NO forKey:@"resume"]' in m
assert not any(s in trace for s in ('readKey','NSLog','SecItem','finger','HostID','Identifier','http:'))
print('PASS static inspection of probe, read-only return, foreground, stage files and auto-pause')

c=(src/'Carrier.c').read_text()
assert 'plist_to_xml(' not in d+c and 'plist_mem_free(' not in d+c
assert 'pocketCarrier(l,&line,recordStep)' in d
assert not any(x in c for x in ('installation_proxy_', 'afc_', 'lockdownd_set_value', 'printf(', 'fopen('))
assert c.count('point(mark,15);')==1 and c.index('point(mark,15);')<c.index('query(ld,"CarrierBundleInfoArray")')<c.index('point(mark,22);')
assert 'point(mark,23+(int)i)' in c
print('PASS R15 request boundary, read-only C code and independent carrier parser')

flow=d[d.index('static void transfer('):d.index('// The probe only ever')]
order=['data=files(target,s.profile)', 'files(3-target,s.profile)', 'pocketFileService(', 'if(!pocketStage(', 's.note=stageMessage(job.error);return;', 'pocketInstallService(', 'identity(l,again)', 'plist_new_string("CarrierBundle")', 'forKey:@"pending"', '[defs synchronize]', 's.submitted=YES', 'installation_proxy_install(client,job.path,opts)', '@finally', 'pocketRemove(&job,a)']
assert [flow.index(i) for i in order]==sorted(flow.index(i) for i in order)
assert d.count('installation_proxy_install(')==1
assert 'installation_proxy_' not in (src/'Stage.c').read_text()
assert 'if(!s.submitted)' in flow and 'removeObjectForKey:@"approved"' in flow
assert 'again.carrier!=s.carrier' in flow and 'eq(s.line,again.line)' in flow and 'eq(s.finger,again.finger)' in flow
assert 'reviewed15' in m and 'packagesOK=deskPackagesReady()' in m and 'allow(switchCN,packagesOK&&' in m and 'allow(switchHK,packagesOK&&' in m
print('PASS dual local package verification, stage before installer, recheck line, no retry on failure')

service=(src/'Services.c').read_text()
assert 'afc_client_connect(' not in d+service and 'installation_proxy_connect(' not in d+service
f=d[d.index('static void probeFiles('):d.index('static void transfer(')]
assert 'pocketFileService(' in f and 'pocketCheckFolder(' in f
for call in ('transfer(', 'pocketInstallService(', 'pocketStage(', 'pocketRemove(', 'afc_make_directory(', 'installation_proxy_', 'afc_file_write('):
    assert call not in f
assert 'probeFiles(ld,pair,s,mode,active,rp);' in read
assert read.index('identity(ld,s)')<read.index('if(target==DESK_FILE_PROBE)')<read.index('probeFiles(ld,pair,s,mode,active,rp);')<read.index('if(!target)return s;')
assert 'DESK_FILE_PROBE automatic:NO probe:NO' in m
assert 'automatic||[defs boolForKey:@"auto"]||[defs integerForKey:@"pending"]' in m
assert service.count('lockdownd_start_service(')==1
assert 'afc_make_directory(' not in service and 'afc_file_write(' not in service
assert 'afc_get_device_info(' in service and 'idevice_start_session(dev,s->pair,0)' in service
assert 'afc2' not in service
print('PASS isolated read-only file-service test and reuse of the live authenticated session')

for method in (flow,f):
    assert method.count('pocketPulseStart(')==method.count('pocketPulseEnd(')==1
    assert method.index('pocketPulseStart(')<method.index('if(!e.step)e=pocketFileService(')<method.index('afc_client_free(')<method.index('pocketPulseEnd(')
assert flow.index('pocketRemove(&job,a)')<flow.index('pocketPulseEnd(')
assert 'sessionLive,&guard,recordStep' in flow and '[defs synchronize]||!sessionLive(&guard)' in flow
assert 'pocketPulse' not in read and 'pocketPulse' not in probe
assert '"com.apple.mobile.heartbeat"' in service
print('PASS heartbeat started before file services and released after cleanup, absent from plain reading')

sess=(src/'Session.c').read_text()
positions=['idevice_pairing_file_from_bytes(', 'idevice_tcp_provider_new(', 'lockdownd_connect(', 'lockdownd_start_session(']
assert [sess.index(w) for w in positions]==sorted(sess.index(w) for w in positions)
assert sess.count('lockdownd_start_session(')==1 and sess.count('=attempt(')==2
assert all(x not in sess for x in ['installation_proxy_', 'afc_', 'lockdownd_start_service(', 'NSLog','printf(', 'fopen('])
assert read.count('deskLogin(')==1 and 'int readOnly=!automatic&&((target==0&&!apnAfter)||target==DESK_FILE_PROBE||target==DESK_APN_CHECK);' in read
assert 'deskLogout(&login);' in read and 's.note=loginHint(loginError,retried);' in read
when_failed=read[read.index('if(loginError.step){'):read.index('Handle ld=useRP?remote.ld:login.ld')]
assert 'return s;' in when_failed and 'pending' not in when_failed and 'setBool:NO forKey:@"resume"' in when_failed
assert 'removeObjectForKey:@"pending"' not in read[:read.index('if(state==CHECK_MATCHED)')]
assert read.index('if(state==CHECK_MATCHED)') < read.index('removeObjectForKey:@"pending"') < read.index('if(!target)return s;') < read.index('transfer(pair,ld')
assert 'deskReadback(pending,s.carrier,eq(s.finger,[defs stringForKey:@"pendingLine"]))' in read
assert 'self->epoch==start' in m and 'hasPrefix:@"A"' in m and 'scheduledTimerWithTimeInterval:16 repeats:NO' in m
assert 'allow(switchCN,packagesOK&&can&&!left&&matched&&result.carrier==1&&!hasPending)' in m
assert 'allow(switchHK,packagesOK&&can&&!left&&matched&&result.carrier==2&&!hasPending)' in m
assert m.count('deskCanFinish(')>=2 and 'allow(retry,can&&canFinish)' in m
print('PASS read-only reconnect policy, paired readback before release, no repeated installation')

assert '重读核对结果' not in m
assert 'if(reply.submitted&&[defs integerForKey:@"pending"]' in m and 'self->result==reply' in m
assert flow.index('installation_proxy_install')<flow.index('identity(l,after)')<flow.index('@finally')
assert 'eq(sel,identity(l,after))' in flow and 'eq(s.line,after.line)' in flow
assert 'eq(s.finger,after.finger)' in flow and 'sessionLive(&guard)' in flow
assert 'deskCanConfirmHere(target,after.carrier' in flow
assert 'if(s.submitted&&s.carrier)' in read and 'if(stillHere()&&target==[defs integerForKey:@"pending"]' in read
q=sess[sess.index('static StageError queryConnection'):sess.index('static StageError attempt')]
assert q.index('idevice_new_tcp_socket(&peer')<q.index('idevice_get_type')<q.index('com.apple.mobile.lockdown')<q.index('lockdownd_new(dev')
assert 'if(automatic&&alternate)' in read and 'allow(autoToggle,!alt&&' in m
assert 'deskPairGuard(record)' in read
assert 'if([defs boolForKey:@"useAlternate"]||!packagesOK' in m
alt=m[m.index('- (void)selectAlternate:'):m.index('- (void)clear{')]
assert 'result=nil' in alt and '[self stopAuto]' in alt
assert 'removeObjectForKey:@"pending"' not in alt and '[self run:' not in alt
a=(src/'Intake.m').read_text().split('// Separate classic pairing record.')[1]
assert 'personal-local-alt' in a and 'kSecAttrAccessibleWhenUnlockedThisDeviceOnly' in a
assert 'SecItemUpdate' not in a and 'savePair(' not in a and 'forgetPair(' not in a
assert 'deskDuplicate(d)' in a and 'deskPairGuard(d)' in a
a=a[a.index('int deskImportAlt('):]
assert a.index('deskPairGuard(d)')<a.index('SecItemAdd(')<a.index('deskAltRecord() isEqual:d')<a.index('deskRemoveImportCopy')
assert not any(x in a for x in ('lockdownd_', 'idevice_', 'installation_proxy_', 'A13 ', 'NSLog'))
print('PASS QueryType, same-session readback, stable button and isolated alternate pairing')

rp=(src/'PairedRP.c').read_text()
intake=(src/'Intake.m').read_text().split('// Read only the RP fields')[1]
assert 'personal-remote' in intake and 'kSecAttrAccessibleWhenUnlockedThisDeviceOnly' in intake
assert 'status==-25300)d=deskPrimaryRecord()' in intake
assert all(w in intake for w in ['public_key','private_key','identifier','alt_irk','deskRPParse(', 'dataWithPropertyList:only'])
assert all(w not in intake for w in ['SecItemUpdate', 'forgetPair(', 'NSLog', 'printf(', 'tunnel_create', 'deskRPLogin'])
importer=intake[intake.index('int deskImportRP('):]
assert importer.index('remoteFields(data)') < importer.index('SecItemAdd(') < importer.index('dedicatedRemote(&status) isEqual:canonical') < importer.index('deskRemoveImportCopy')
assert 'if(automatic&&(!deskApprovedRoute()' in read and 'if(automatic&&!deskApprovedRoute())' in m
assert 'if(useRP&&alternate)' in read and 'if(useRP&&!record)' in read
assert 'deskRPLogout(&remote);' in read and 'useRP?remote.ld:login.ld' in read
assert read.index('deskRPLogin(')<read.index('if(loginError.step)')<read.index('identity(ld,s)')<read.index('if(!target)return s;')
assert 'deskRPFiles(' in f and 'deskRPInstaller(' not in f
assert flow.index('deskRPFiles(')<flow.index('pocketStage(')<flow.index('deskRPInstaller(')<flow.index('identity(l,again)')<flow.index('installation_proxy_install(')
assert read.count('setBool:!alternate&&[defs boolForKey:@"resume"]&&deskApprovedRoute()')==2
assert 'if(reply.submitted&&[defs integerForKey:@"pending"]&&![defs boolForKey:@"useAlternate"]' in m
assert 'deskRPRecord' not in probe and 'deskRPLogin(' not in probe
assert all(x not in rp for x in ['rp_pairing_file_to_bytes','rp_pairing_file_generate','rp_pairing_file_write','installation_proxy_install(', 'lockdownd_start_session(', 'lockdownd_set_value(', 'remote_pairing_lockdown_pair('])
assert '{192,0},{10,7,0,1}' in rp and 'lockdownd_connect_rsd(' in rp
print('PASS local RP intake isolation, separate authentication, trusted readback and single foreground installation path')

assert 'deskCurrentRoute()!=route' in m and 'self->epoch!=foregroundID' in m
assert 'setInteger:route forKey:@"approvedRoute"' in m and 'removeObjectForKey:@"approvedRoute"' in m
assert m.count('setBool:YES forKey:@"auto"]')==1
assert read.index('if(automatic&&(!deskApprovedRoute()') < read.index('checkNetwork(s,active)')
assert read.rindex('if(automatic&&(!deskApprovedRoute()') < read.index('transfer(pair,ld')
patch=(src.parent/'upstream/verify-only.patch').read_text()
added='\n'.join(line[1:] for line in patch.splitlines() if line.startswith('+') and not line.startswith('+++'))
assert 'pocket_verified_rp_tunnel' in patch and 'pocket_verified_rp_tunnel' in rp
assert 'tunnel_create_rppairing' not in rp
assert not any(key in added for key in ('rpc.pair(', 'rpc.connect(', 'get_pin(', 'pairing_file_generate('))
assert added.index('rpc.attempt_pair_verify().await?') < added.index('rpc.validate_pairing(rpf).await?') < added.index('finish_tunnel(')
print('PASS explicit opt-in, connection mode check, single existing-record handshake and no new trust requests')

assert 'again.profile!=s.profile' in flow and 'after.profile==s.profile' in flow
assert 'pendingProfile' in d and 'prior!=s.profile' in read
assert 'expectedProfile!=s.profile' in read and 'approvedProfile' in m
assert 'nameOf(reply.carrier,reply.profile)' in m and 'nameOf(t,result.profile)' in m
assert '74.5.' not in m
assert 'deskPackagesReady()' in m and 'pocketProfile(s.profile)' in d
print('PASS model and build gates, per-profile cache, explicit opt-in and readback')

assert 'legacy+wg>1' in d and 'if(!wifi||(!legacy&&!wg))' not in d
assert 'if(deskUsesWG(mode))' in probe and 'if(!deskCheckWG(' in probe
assert '!configOK&&deskUsesWG(modeID)' in m
assert 'modeID==localPath()' in m and 'mode!=localPath()' in d
assert 'fileOnly||(t==0&&modeID!=110)' in m and 'reply.finger&&reply.carrier' in m
assert 'testedMode=0' in m and 'testedMode==path' in m
assert 'deskCanSubmit(' in flow and 'deskCanSubmit(' in read and 'deskCanSubmit(' in m
assert flow.index('deskCanSubmit(')<flow.index('pocketStage(')
assert read.index('deskCanSubmit(')<read.index('record=useRP?')
assert 'setBool:YES forKey:@"callsApproved14"' in m and 'removeObjectForKey:@"callsApproved14"' in m
assert 'path!=[defs integerForKey:@"network14"]' in m and 'mode!=[defs integerForKey:@"network14"]' in d
assert 'confirmed:(t==2)' in m and 'confirmed:[defs boolForKey:@"callsApproved14"]' in m
assert '仍有呼叫失败时请取消' in m and '若通话仍有故障，请取消' in m
print("PASS offline route recheck, fresh file probe on no-Wi-Fi path, explicit voice approval and manual HK recovery")

assert "IdeviceError::InternalError" not in added
assert added.count('TcpStream::connect(socket_addr)')==1
err=read[read.index('if(loginError.step)'):read.index('Handle ld=useRP')]
assert 's.note=loginHint(loginError,retried)' in err and 'if(loginError.step==81)' in err
assert '上次提交待核对' in err and '本次未提交' in err and '本次只读' in err
assert all(x not in err for x in ('removeObjectForKey:@"pending','deskRPLogin(','deskLogin(','transfer('))
guide=m[m.index('if(!busy&&!locating&&rp&&[result.note hasPrefix:@"A81"]'):m.index('autoToggle.on=[defs boolForKey:@"auto"];')]
assert 'primaryReady' in guide and 'path==110' in guide
assert 'selectRP:' not in guide and '[self run:' not in guide and '[self read]' not in guide
print("PASS A81 distinguishes failed readback from non-submission and does not start new actions")
assert read.index('const BOOL waiting=[defs integerForKey:@"pending"]!=0;')<read.index('StageError loginError=useRP?')
assert 'NSString *outcome=waiting?' in err and 'target>0?' in err

a=(src/'APN.m').read_text()
assert read.count('syncAPN(')==5 and read.count('APN_STATUS,APN_INSPECT,stillHere)')==2
assert read.count('APN_CONFIRMED,')==2
assert read.index('if(onlyAPN){') < read.index('wanted?APN_MANUAL:APN_STATUS') < read.index('if(target==DESK_FILE_PROBE)')
assert 'if(apnAfter)syncAPN(ld,pair,rp,s,mode,APN_CONFIRMED,(int)pending,stillHere);' in read
assert read.index('if(s.submitted&&s.carrier)') < read.index('APN_CONFIRMED,target,stillHere)')
assert 'if(after&&(!apnArmed(s,mode)||wanted!=s.carrier))' in a
assert 'if(after&&apnArmedAction(s)==APN_INSPECT){origin=APN_STATUS;wanted=APN_INSPECT;}' in a
assert 'if(!target&&apnPolicy()==APN_RESIDENT)' in read
assert 'if(restore)' in read and 'if(automatic||apnPolicy()==APN_OFF||[defs integerForKey:@"pending"])' in read
assert 'if(onlyAPN||restore)expected=apnBinding(result)' in m and 'eq(expected,restore?apnBinding(s):s.finger)' in read
assert 'apnArm(s,target,mode,restore)' in flow
assert m.count('self run:(change?DESK_RESTORE_HK:DESK_APN_HK)')==1
restore=m[m.index('- (void)restoreHK{'):m.index('- (void)read{')]
assert restore.index('确认恢复')<restore.index('[self stopAuto]')<restore.index('DESK_RESTORE_HK')
assert 'testedMode!=net' in restore and 'self->result!=seen' in restore and 'self->epoch!=start' in restore
assert 'apnInitialize();' in m and 'initWithItems:@[@"常驻",@"跟随",@"关闭"]' in m
assert 'eq(binding,apnBinding(fresh))&&fresh.carrier==s.carrier' in d
assert a.index('!verifyLine()')<a.index('code=pocket_apn_run(')
assert 'action==1&&!owned' in a and 'action&&action!=target' in a
assert m.count('run:DESK_APN_AFTER')==1 and 'self->result==reply' in m
assert m.count('apnChoose(APN_FOLLOW,seen);')==1
assert '[self run:DESK_APN_CHECK automatic:NO probe:NO]' in m
print('PASS separate APN status, manual action and two confirmed switch paths')

assert 'if(onlyAPN)checkedMode=apnReadMode;' in m
assert '(fileOnly||t==0||onlyAPN||t==DESK_APN_AFTER||reply.submitted))self->apnReadMode=modeID;' in m
assert '(fileOnly||(t==0&&modeID!=110)))self->testedMode=modeID;' in m
assert 'if(t>0&&!deskCanSubmit(modeID,checkedMode,t,automatic,voiceConfirmed))' in m
print('PASS separate APN and carrier permissions for Pocket03 without Wi-Fi')

# A saved RP alone must never hide both classic import paths.
assert 'BOOL rpOnly=rp&&rpReady&&!primaryReady;' in m
assert 'pairBtn.hidden=primaryReady;' in m and 'if(!pairBtn.hidden){place(pairBtn,18,next,v,44);next+=54;}' in m
assert 'rpOnly?@"导入传统配对 · 保留 RP"' in m
assert 'allow(rpBtn,!busy&&!locating&&(!rp||primaryReady||rpOnly))' in m
assert 'else if(rpReady)[self ipccImportLocal:sender];' in m
launch=m[m.index('- (void)viewDidLoad{'):m.index('- (void)viewDidLayoutSubviews{')]
assert 'BOOL first18=![defs boolForKey:@"reviewed18"]' in launch and '||first18)' in launch
assert '[defs setBool:NO forKey:@"auto"];[defs setBool:NO forKey:@"resume"]' in launch
assert 'removeObjectForKey:@"pending"' not in launch
assert 'SecItemUpdate' not in d
print("PASS A81 classic import controls are visible with RP alone, upgrade pauses automation and keeps pending state")
