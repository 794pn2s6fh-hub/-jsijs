from pathlib import Path
import hashlib

ROOT = Path(__file__).parent
SRC = ROOT / 'Sources'
PROJ_DIR = ROOT / 'FacetWatch.xcodeproj'
PROJ_DIR.mkdir(exist_ok=True)

def oid(label):
    return hashlib.md5(label.encode()).hexdigest().upper()[:24]

def q(s):
    return '"' + str(s).replace('\\', '\\\\').replace('"', '\\"').replace('\n','\\n') + '"'

# Xcode project file references and nested groups.
file_refs = {}
build_files = []
resource_build_files = []
source_build_files = []
group_children = {}

source_files = sorted([p for p in SRC.rglob('*') if p.is_file() and 'Assets.xcassets' not in p.parts])

# Add the asset catalog as a single folder reference.
asset_catalog = SRC / 'Assets.xcassets'
asset_rel = asset_catalog.relative_to(ROOT).as_posix()
asset_id = oid('file:' + asset_rel)
file_refs[asset_rel] = asset_id
resource_build_files.append((oid('resource:' + asset_rel), asset_id))
build_files.append(resource_build_files[-1])

# Build target sources and resources.
for p in source_files:
    rel = p.relative_to(ROOT).as_posix()
    ext = p.suffix.lower()
    fid = oid('file:' + rel)
    file_refs[rel] = fid
    if ext in ('.swift', '.m', '.mm', '.c', '.cc'):
        bid = oid('build:' + rel)
        source_build_files.append((bid, fid))
        build_files.append((bid, fid))
    elif ext in ('.caf', '.m4a', '.strings'):
        bid = oid('resource:' + rel)
        resource_build_files.append((bid, fid))
        build_files.append((bid, fid))
    elif ext == '.xcassets':
        bid = oid('resource:' + rel)
        resource_build_files.append((bid, fid))
        build_files.append((bid, fid))

# Info/entitlements are referenced in the root group but not build phases.
for rel in ('WatchInfo.plist', 'Watch.entitlements', 'project.yml', 'README.md', 'build.sh'):
    fid = oid('file:' + rel)
    file_refs[rel] = fid

# File type resolver.
def file_type(rel):
    p = Path(rel)
    ext = p.suffix.lower()
    if ext == '.swift': return 'sourcecode.swift'
    if ext == '.m': return 'sourcecode.c.objc'
    if ext == '.h': return 'sourcecode.c.h'
    if ext == '.strings': return 'text.plist.strings'
    if ext == '.plist': return 'text.plist.xml'
    if ext == '.entitlements': return 'text.plist.entitlements'
    if ext == '.caf': return 'audio.caf'
    if ext == '.m4a': return 'audio.m4a'
    if ext == '.png': return 'image.png'
    if rel.endswith('.xcassets'): return 'folder.assetcatalog'
    if ext == '.yml': return 'text'
    if ext == '.md': return 'text'
    if ext == '.sh': return 'text.script.sh'
    return 'file'

# Directory tree for groups; localized resource strings are normal file refs under lproj.
children_by_dir = {}
for rel, fid in file_refs.items():
    p = Path(rel)
    parent = p.parent.as_posix()
    children_by_dir.setdefault(parent, []).append((p.name, rel, fid, p.is_dir()))

# Add group IDs for all directories.
group_ids = {'ROOT': oid('group:root')}
all_dirs = set()
for rel in file_refs:
    p = Path(rel).parent
    while str(p) not in ('.',''):
        all_dirs.add(p.as_posix())
        p = p.parent
for d in sorted(all_dirs, key=lambda x: (x.count('/'), x)):
    group_ids[d] = oid('group:' + d)

# PBXGroup objects.
groups = []
# Root group has Sources plus root-level project files.
root_children = []
for rel in ('Sources',):
    root_children.append(group_ids[rel])
for rel in ('WatchInfo.plist','Watch.entitlements','project.yml','README.md','build.sh'):
    root_children.append(file_refs[rel])
groups.append((group_ids['ROOT'], 'FacetWatch', root_children, None))

# Recursively create groups for directories.
for d in sorted(all_dirs, key=lambda x: (-x.count('/'), x)):
    direct = []
    # Child directories
    prefix = d + '/'
    child_dirs = [x for x in all_dirs if x.startswith(prefix) and '/' not in x[len(prefix):]]
    for child in sorted(child_dirs):
        direct.append(group_ids[child])
    # Direct files
    for rel, fid in sorted(file_refs.items()):
        parent = Path(rel).parent.as_posix()
        if parent == d:
            direct.append(fid)
    name = Path(d).name
    groups.append((group_ids[d], name, direct, None))

# PBXFileReference objects.
refs = []
for rel, fid in file_refs.items():
    name = Path(rel).name
    refs.append((fid, name, file_type(rel), rel))
product_ref = oid('product:Facet Watch App.app')
refs.append((product_ref, 'Facet Watch App.app', 'wrapper.application', None))

# Build files
bf_objs = []
for bid, fid in build_files:
    bf_objs.append((bid, fid))

# Build settings.
def build_config(config, target=False):
    if target:
        common = {
            'ASSETCATALOG_COMPILER_APPICON_NAME': 'AppIcon',
            'CODE_SIGN_ENTITLEMENTS': 'Watch.entitlements',
            'CODE_SIGN_STYLE': 'Automatic',
            'CODE_SIGNING_ALLOWED': 'NO',
            'CODE_SIGNING_REQUIRED': 'NO',
            'CODE_SIGN_IDENTITY': '',
            'CURRENT_PROJECT_VERSION': '1',
            'GENERATE_INFOPLIST_FILE': 'NO',
            'INFOPLIST_FILE': 'WatchInfo.plist',
            'LD_RUNPATH_SEARCH_PATHS': '$(inherited) @executable_path/Frameworks',
            'MARKETING_VERSION': '0.2.6',
            'OTHER_LDFLAGS': '$(inherited) -Wl,-no_compact_unwind -lsqlite3',
            'PRODUCT_BUNDLE_IDENTIFIER': 'com.huami.facet.watchkitapp',
            'PRODUCT_NAME': 'Facet Watch App',
            'SDKROOT': 'watchos',
            'SKIP_INSTALL': 'NO',
            'SUPPORTED_PLATFORMS': 'watchos watchsimulator',
            'SWIFT_ACTIVE_COMPILATION_CONDITIONS': '$(inherited) FACET_WATCHOS',
            'SWIFT_OBJC_BRIDGING_HEADER': 'Sources/Access/Watch-Bridging-Header.h',
            'SWIFT_VERSION': '5.0',
            'TARGETED_DEVICE_FAMILY': '4',
            'WATCHOS_DEPLOYMENT_TARGET': '26.0',
            'ENABLE_PREVIEWS': 'YES',
            'CLANG_ENABLE_MODULES': 'YES',
            'CLANG_ENABLE_OBJC_ARC': 'YES',
        }
    else:
        common = {
            'CLANG_ENABLE_MODULES': 'YES',
            'CLANG_ENABLE_OBJC_ARC': 'YES',
            'SDKROOT': 'watchos',
            'SUPPORTED_PLATFORMS': 'watchos watchsimulator',
            'SWIFT_VERSION': '5.0',
            'WATCHOS_DEPLOYMENT_TARGET': '26.0',
            'ENABLE_USER_SCRIPT_SANDBOXING': 'NO',
        }
    if config == 'Debug':
        common.update({'DEBUG_INFORMATION_FORMAT':'dwarf', 'SWIFT_OPTIMIZATION_LEVEL':'-Onone', 'GCC_OPTIMIZATION_LEVEL':'0', 'ENABLE_TESTABILITY':'YES', 'GCC_PREPROCESSOR_DEFINITIONS':'DEBUG=1 $(inherited)'})
    else:
        common.update({'DEBUG_INFORMATION_FORMAT':'dwarf-with-dsym', 'SWIFT_OPTIMIZATION_LEVEL':'-O', 'GCC_OPTIMIZATION_LEVEL':'s', 'VALIDATE_PRODUCT':'YES'})
    return common

def settings_block(settings, indent='                '):
    out = ['{']
    for k, v in sorted(settings.items()):
        out.append(f'{indent}{k} = {q(v)};')
    out.append(indent[:-4] + '}')
    return '\n'.join(out)

# Object IDs.
project_id = oid('PBXProject:FacetWatch')
target_id = oid('PBXNativeTarget:FacetWatch')
products_group_id = oid('group:Products')
sources_phase = oid('phase:sources')
frameworks_phase = oid('phase:frameworks')
resources_phase = oid('phase:resources')
project_debug = oid('config:project:Debug')
project_release = oid('config:project:Release')
target_debug = oid('config:target:Debug')
target_release = oid('config:target:Release')
project_config_list = oid('configlist:project')
target_config_list = oid('configlist:target')
package_ref = oid('package:ZIPFoundation')
package_product = oid('packageproduct:ZIPFoundation')
package_build_file = oid('build:package:ZIPFoundation')

lines = []
lines += ['// !$*UTF8*$!', '{', '\tarchiveVersion = 1;', '\tclasses = {', '\t};', '\tobjectVersion = 60;', '\tobjects = {']

# PBXBuildFile
lines.append('\n/* Begin PBXBuildFile section */')
for bid, fid in build_files:
    lines.append(f'\t\t{bid} /* {next((r[1] for r in refs if r[0]==fid), fid)} in {"Sources" if (bid, fid) in source_build_files else "Resources"} */ = {{isa = PBXBuildFile; fileRef = {fid}; }};')
lines.append('/* End PBXBuildFile section */')

# File refs
lines.append('\n/* Begin PBXFileReference section */')
for fid, name, typ, path in refs:
    if path is None:
        lines.append(f'\t\t{fid} /* {name} */ = {{isa = PBXFileReference; explicitFileType = {q(typ)}; includeInIndex = 0; path = {q(name)}; sourceTree = BUILT_PRODUCTS_DIR; }};')
    elif path.endswith('.xcassets'):
        lines.append(f'\t\t{fid} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = {q(typ)}; path = {q(name)}; sourceTree = "<group>"; }};')
    else:
        lines.append(f'\t\t{fid} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = {q(typ)}; path = {q(name)}; sourceTree = "<group>"; }};')
lines.append('/* End PBXFileReference section */')

# Framework phases
lines.append('\n/* Begin PBXFrameworksBuildPhase section */')
lines.append(f'\t\t{package_build_file} /* ZIPFoundation in Frameworks */ = {{isa = PBXBuildFile; productRef = {package_product}; }};')
lines.append(f'\t\t{frameworks_phase} /* Frameworks */ = {{isa = PBXFrameworksBuildPhase; buildActionMask = 2147483647; files = ( {package_build_file}, ); runOnlyForDeploymentPostprocessing = 0; }};')
lines.append('/* End PBXFrameworksBuildPhase section */')

# Groups
lines.append('\n/* Begin PBXGroup section */')
for gid, name, children, path in groups:
    ch = ', '.join(children)
    if gid == group_ids['ROOT']:
        lines.append(f'\t\t{gid} /* {name} */ = {{isa = PBXGroup; children = ( {ch} ); name = {q(name)}; sourceTree = "<group>"; }};')
    else:
        lines.append(f'\t\t{gid} /* {name} */ = {{isa = PBXGroup; children = ( {ch} ); name = {q(name)}; path = {q(name)}; sourceTree = "<group>"; }};')
lines.append(f'\t\t{products_group_id} /* Products */ = {{isa = PBXGroup; children = ( {product_ref}, ); name = Products; sourceTree = "<group>"; }};')
lines.append('/* End PBXGroup section */')

# Native target
lines.append('\n/* Begin PBXNativeTarget section */')
lines.append(f'''\t\t{target_id} /* FacetWatch */ = {{
\t\t\tisa = PBXNativeTarget;
\t\t\tbuildConfigurationList = {target_config_list};
\t\t\tbuildPhases = ( {sources_phase}, {frameworks_phase}, {resources_phase}, );
\t\t\tbuildRules = ( );
\t\t\tdependencies = ( );
\t\t\tname = FacetWatch;
\t\t\tpackageProductDependencies = ( {package_product}, );
\t\t\tproductName = "Facet Watch App";
\t\t\tproductReference = {product_ref};
\t\t\tproductType = "com.apple.product-type.application";
\t\t}};''')
lines.append('/* End PBXNativeTarget section */')

# Project object
lines.append('\n/* Begin PBXProject section */')
lines.append(f'''\t\t{project_id} /* Project object */ = {{
\t\t\tisa = PBXProject;
\t\t\tattributes = {{
\t\t\t\tBuildIndependentTargetsInParallel = YES;
\t\t\t\tLastUpgradeCheck = 2700;
\t\t\t\tTargetAttributes = {{ {target_id} = {{ CreatedOnToolsVersion = 27.1; }}; }};
\t\t\t}};
\t\t\tbuildConfigurationList = {project_config_list};
\t\t\tcompatibilityVersion = "Xcode 16.0";
\t\t\tdevelopmentRegion = en;
\t\t\thasScannedForEncodings = 0;
\t\t\tknownRegions = ( en, Base, zh_Hans, zh_Hant, );
\t\t\tmainGroup = {group_ids['ROOT']};
\t\t\tpackageReferences = ( {package_ref}, );
\t\t\tproductRefGroup = {products_group_id};
\t\t\tprojectDirPath = "";
\t\t\tprojectRoot = "";
\t\t\ttargets = ( {target_id}, );
\t\t}};''')
lines.append('/* End PBXProject section */')

# Build phases
lines.append('\n/* Begin PBXResourcesBuildPhase section */')
res_ids = [bid for bid, _ in resource_build_files]
lines.append(f'\t\t{resources_phase} /* Resources */ = {{isa = PBXResourcesBuildPhase; buildActionMask = 2147483647; files = ( {", ".join(res_ids)} ); runOnlyForDeploymentPostprocessing = 0; }};')
lines.append('/* End PBXResourcesBuildPhase section */')
lines.append('\n/* Begin PBXSourcesBuildPhase section */')
src_ids = [bid for bid, _ in source_build_files]
lines.append(f'\t\t{sources_phase} /* Sources */ = {{isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = ( {", ".join(src_ids)} ); runOnlyForDeploymentPostprocessing = 0; }};')
lines.append('/* End PBXSourcesBuildPhase section */')

# Package refs/deps
lines.append('\n/* Begin XCRemoteSwiftPackageReference section */')
lines.append(f'\t\t{package_ref} /* XCRemoteSwiftPackageReference "ZIPFoundation" */ = {{isa = XCRemoteSwiftPackageReference; repositoryURL = "https://github.com/weichsel/ZIPFoundation.git"; requirement = {{ kind = exactVersion; version = 0.9.21; }}; }};')
lines.append('/* End XCRemoteSwiftPackageReference section */')
lines.append('\n/* Begin XCSwiftPackageProductDependency section */')
lines.append(f'\t\t{package_product} /* ZIPFoundation */ = {{isa = XCSwiftPackageProductDependency; package = {package_ref}; productName = ZIPFoundation; }};')
lines.append('/* End XCSwiftPackageProductDependency section */')

# Configurations
lines.append('\n/* Begin XCBuildConfiguration section */')
for cid, cfg, is_target in [(project_debug,'Debug',False),(project_release,'Release',False),(target_debug,'Debug',True),(target_release,'Release',True)]:
    lines.append(f'\t\t{cid} /* {cfg} */ = {{isa = XCBuildConfiguration; buildSettings = {settings_block(build_config(cfg,is_target), '\t\t\t\t')}; name = {cfg}; }};')
lines.append('/* End XCBuildConfiguration section */')

# Config lists
lines.append('\n/* Begin XCConfigurationList section */')
lines.append(f'\t\t{project_config_list} /* Build configuration list for PBXProject */ = {{isa = XCConfigurationList; buildConfigurations = ( {project_debug}, {project_release}, ); defaultConfigurationIsVisible = 0; defaultConfigurationName = Release; }};')
lines.append(f'\t\t{target_config_list} /* Build configuration list for PBXNativeTarget "FacetWatch" */ = {{isa = XCConfigurationList; buildConfigurations = ( {target_debug}, {target_release}, ); defaultConfigurationIsVisible = 0; defaultConfigurationName = Release; }};')
lines.append('/* End XCConfigurationList section */')

lines += ['\t};', f'\trootObject = {project_id};', '}']
(PROJ_DIR/'project.pbxproj').write_text('\n'.join(lines) + '\n')
print('Generated', PROJ_DIR/'project.pbxproj')
print('Swift/ObjC source files:', len(source_build_files), 'Resources:', len(resource_build_files))
