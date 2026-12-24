"""Generate a disposable Xcode build scaffold. Never touches App sources or signs."""
import argparse, hashlib, json, pathlib, plistlib, re
P = pathlib.Path
base=P(__file__).resolve().parents[1]
def uid(name): return hashlib.sha256(name.encode()).hexdigest()[:24].upper()
def encode(x):
    if isinstance(x,dict): return '{\n'+''.join(k+' = '+encode(v)+';\n' for k,v in x.items())+'}'
    if isinstance(x,list): return '( '+''.join(encode(v)+', ' for v in x)+')'
    return str(x) if re.fullmatch('[A-F0-9]{24}|[0-9]+',str(x)) else json.dumps(str(x),ensure_ascii=False)
def build(bundle, ext, group, number):
    target=base/('WithWidgets' if ext else 'Core')
    if target.exists(): raise SystemExit('Output exists. Keep changes and use a clean working copy.')
    obj={}
    def add(key,isa,**props):
        ident=uid(key)
        assert ident not in obj
        obj[ident]=dict(isa=isa,**props)
        return ident
    def configs(name,settings):
        ids=[]
        for config in ['Debug','Release']:
            b=dict(settings)
            b['SWIFT_OPTIMIZATION_LEVEL']='-Onone' if config=='Debug' else '-O'
            if config=='Debug':b['SWIFT_ACTIVE_COMPILATION_CONDITIONS']='DEBUG'
            ids.append(add(name+config,'XCBuildConfiguration',name=config,buildSettings=b))
        return add(name+'list','XCConfigurationList',buildConfigurations=ids,defaultConfigurationIsVisible=0,defaultConfigurationName='Release')
    def ref(path):
        return add(path,'PBXFileReference',lastKnownFileType='sourcecode.swift',sourceTree='SOURCE_ROOT',path='../'+path)
    app=sorted('App/'+p.name for p in (base/'App').glob('*.swift'))
    assert app
    shared=['App/SodaSurface.swift']
    app.remove(shared[0])
    extra=['Extension/SodaWidget.swift'] if ext else []
    refs={p:ref(p) for p in app+shared+extra}
    products=[]; targets=[]; plists={}
    for name,files,kind,suffix,bid in ([('SodaWidgets',shared+extra,'app-extension','appex',bundle+'.widgets')] if ext else [])+[('Soda',app+shared,'application','app',bundle)]:
        widget=suffix=='appex'
        info=dict(CFBundleName=name,CFBundleDisplayName='Soda 今天' if widget else 'Soda 小苏打',CFBundleIdentifier='$(PRODUCT_BUNDLE_IDENTIFIER)',CFBundleExecutable='$(EXECUTABLE_NAME)',CFBundleInfoDictionaryVersion='6.0',CFBundlePackageType='XPC!' if widget else 'APPL',CFBundleShortVersionString='3.7.0',CFBundleVersion=str(number))
        settings=dict(PRODUCT_NAME=name,PRODUCT_BUNDLE_IDENTIFIER=bid,INFOPLIST_FILE=name+'.plist',GENERATE_INFOPLIST_FILE='NO',MARKETING_VERSION='3.7.0',CURRENT_PROJECT_VERSION=str(number),SWIFT_VERSION='5.9',SWIFT_STRICT_CONCURRENCY='minimal',IPHONEOS_DEPLOYMENT_TARGET='26.0',SDKROOT='iphoneos',TARGETED_DEVICE_FAMILY='1',LD_RUNPATH_SEARCH_PATHS=['$(inherited)','@executable_path/Frameworks'])
        if widget:
            settings.update(APPLICATION_EXTENSION_API_ONLY='YES',SKIP_INSTALL='YES',OTHER_LDFLAGS=['$(inherited)','-Wl,-application_extension'])
            settings['LD_RUNPATH_SEARCH_PATHS'].append('@executable_path/../../Frameworks')
            info['NSExtension']=dict(NSExtensionPointIdentifier='com.apple.widgetkit-extension')
        else:
            info.update(UILaunchScreen={},NSMicrophoneUsageDescription='按下语音按钮后录制你说出的记账或待办内容。',NSSpeechRecognitionUsageDescription='将你说出的内容转换为可核对的文字。',NSLocationWhenInUseUsageDescription='使用所在位置查询本地天气。',CFBundleURLTypes=[dict(CFBundleURLSchemes=['sodashop'],CFBundleURLName=bid)])
            if ext: info['NSSupportsLiveActivities']=True
        if group:
            info['AppGroupId']=group
            settings['CODE_SIGN_ENTITLEMENTS']=name+'.entitlements'
            plists[name+'.entitlements']={'com.apple.security.application-groups':[group]}
        plists[name+'.plist']=info
        prod=add(name+'prod','PBXFileReference',explicitFileType='wrapper.app-extension' if widget else 'wrapper.application',includeInIndex=0,path=name+'.'+suffix,sourceTree='BUILT_PRODUCTS_DIR')
        products.append(prod)
        phases=[]; deps=[]
        for phase in ['Sources','Frameworks','Resources']:
            builds=[add(name+f,'PBXBuildFile',fileRef=refs[f]) for f in files] if phase=='Sources' else []
            phases.append(add(name+phase,'PBX'+phase+'BuildPhase',files=builds,buildActionMask=2147483647,runOnlyForDeploymentPostprocessing=0))
        if ext and not widget:
            proxy=add('proxy','PBXContainerItemProxy',containerPortal=uid('project'),proxyType=1,remoteGlobalIDString=targets[0],remoteInfo='SodaWidgets')
            deps.append(add('dep','PBXTargetDependency',target=targets[0],targetProxy=proxy))
            embed=add('embed','PBXBuildFile',fileRef=products[0],settings={'ATTRIBUTES':['RemoveHeadersOnCopy']})
            phases.append(add('plugins','PBXCopyFilesBuildPhase',name='Embed App Extensions',dstPath='',dstSubfolderSpec=13,files=[embed],buildActionMask=2147483647,runOnlyForDeploymentPostprocessing=0))
        targets.insert(0,add(name,'PBXNativeTarget',name=name,buildConfigurationList=configs(name,settings),buildPhases=phases,dependencies=deps,buildRules=[],productName=name,productReference=prod,productType='com.apple.product-type.'+kind))
    pg=add('products','PBXGroup',name='Products',sourceTree='<group>',children=products)
    mg=add('main','PBXGroup',sourceTree='<group>',children=list(refs.values())+[pg])
    root=add('project','PBXProject',mainGroup=mg,productRefGroup=pg,targets=targets,projectDirPath='',projectRoot='',knownRegions=['zh-Hans','Base'],developmentRegion='zh-Hans',compatibilityVersion='Xcode 14.0',buildConfigurationList=configs('common',{'CLANG_ENABLE_MODULES':'YES'}))
    tree=dict(archiveVersion=1,classes={},objectVersion=56,objects=obj,rootObject=root)
    raw=encode(tree)
    assert all(v in obj for v in re.findall(r'\b[A-F0-9]{24}\b',raw))
    assert all((base/p).is_file() for p in refs)
    project=target/'Soda.xcodeproj'
    project.mkdir(parents=True)
    (project/'project.pbxproj').write_text('// !$*UTF8*$!\n'+raw+'\n',encoding='utf-8')
    for path,info in plists.items():(target/path).write_bytes(plistlib.dumps(info))
    print(project, len(obj),'objects')
if __name__=='__main__':
    ap=argparse.ArgumentParser()
    ap.add_argument('--bundle',required=True)
    ap.add_argument('--widgets',action='store_true')
    ap.add_argument('--group')
    ap.add_argument('--build',type=int,default=3701)
    a=ap.parse_args()
    if not re.fullmatch(r'[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+){2,}',a.bundle) or a.build<1:ap.error('Check bundle and build')
    if a.group and (not a.widgets or not re.fullmatch(r'group\.[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+',a.group)):ap.error('Check widgets and group')
    build(a.bundle,a.widgets,a.group,a.build)
