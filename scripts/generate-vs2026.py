"""Generate a VS 2026 Makefile solution for editing and building the UWP port."""
from pathlib import Path
import uuid
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'build' / 'visual-studio'
GUID = '{486C131A-476A-4918-B6DF-2BBD8ED57722}'
NS = 'http://schemas.microsoft.com/developer/msbuild/2003'
ET.register_namespace('', NS)


def node(parent, tag, value=None, **attributes):
    result = ET.SubElement(parent, f'{{{NS}}}{tag}', attributes)
    if value is not None:
        result.text = value
    return result


project = ET.Element(f'{{{NS}}}Project', DefaultTargets='Build', ToolsVersion='Current')
configurations = node(project, 'ItemGroup', Label='ProjectConfigurations')
for configuration in ('Development', 'Release'):
    item = node(configurations, 'ProjectConfiguration', Include=f'{configuration}|x64')
    node(item, 'Configuration', configuration)
    node(item, 'Platform', 'x64')
globals_ = node(project, 'PropertyGroup', Label='Globals')
node(globals_, 'ProjectGuid', GUID)
node(globals_, 'Keyword', 'MakeFileProj')
node(globals_, 'ProjectName', 'Source Xbox UWP')
node(globals_, 'WindowsTargetPlatformVersion', '10.0.26100.0')
node(project, 'Import', Project=r'$(VCTargetsPath)\Microsoft.Cpp.Default.props')
for configuration in ('Development', 'Release'):
    group = node(project, 'PropertyGroup', Label='Configuration',
                 Condition=f"'$(Configuration)|$(Platform)'=='{configuration}|x64'")
    node(group, 'ConfigurationType', 'Makefile')
    node(group, 'PlatformToolset', 'v145')
node(project, 'Import', Project=r'$(VCTargetsPath)\Microsoft.Cpp.props')
properties = node(project, 'PropertyGroup')
node(properties, 'RepoRoot', "$([System.IO.Path]::GetFullPath('$(MSBuildThisFileDirectory)..\\..\\'))")
node(properties, 'OutDir', '$(RepoRoot)build\\visual-studio\\$(Configuration)\\')
node(properties, 'IntDir', '$(OutDir)obj\\')
node(properties, 'NMakePreprocessorDefinitions',
     'WIN32;_WIN32;WIN64;PLATFORM_64BITS;PLATFORM_UWP;WINAPI_FAMILY=WINAPI_FAMILY_APP;'
     'USE_SDL;DX_TO_GL_ABSTRACTION;TOGLES;HL2_DLL;NO_VCR;NO_MALLOC_OVERRIDE;NDEBUG;'
     '$(NMakePreprocessorDefinitions)')
includes = ['public', 'public/tier0', 'public/tier1', 'common', 'engine',
            'game/shared', 'game/client', 'game/server', 'thirdparty/SDL',
            'thirdparty/zlib', 'dx9sdk/include']
node(properties, 'NMakeIncludeSearchPath', ';'.join('$(RepoRoot)' + p.replace('/', '\\') for p in includes)
     + ';$(NMakeIncludeSearchPath)')
node(properties, 'AdditionalOptions', '/std:c++17 $(AdditionalOptions)')
for configuration in ('Development', 'Release'):
    group = node(project, 'PropertyGroup', Condition=f"'$(Configuration)'=='{configuration}'")
    for target, action in [('NMakeBuildCommandLine', 'Build'),
                           ('NMakeReBuildCommandLine', 'Rebuild'), ('NMakeCleanCommandLine', 'Clean')]:
        command = ('powershell.exe -NoProfile -ExecutionPolicy Bypass -File '
                   '"$(RepoRoot)scripts\\visual-studio-build.ps1" -Action ' + action)
        if configuration == 'Development':
            command += ' -SkipPackage'
        node(group, target, command)
    output = ('vs-app\\SourceHL2.exe' if configuration == 'Development'
              else 'dist\\SourceHL2Uwp-x64.appx')
    node(group, 'NMakeOutput', '$(RepoRoot)build\\uwp-hl2\\' + output)

folders = ['engine', 'game/client', 'game/server', 'game/shared', 'game/gamepadui',
           'gameui', 'public', 'common', 'appframework', 'filesystem', 'inputsystem',
           'materialsystem', 'togles', 'tier0', 'tier1', 'tier2', 'tier3', 'vstdlib',
           'vgui2', 'vguimatsurface', 'studiorender', 'datacache', 'soundemittersystem',
           'particles', 'video', 'platform', 'scripts']
items = {}
for folder in folders:
    for path in (ROOT / folder).rglob('*'):
        if not path.is_file() or '__pycache__' in path.parts:
            continue
        if path.suffix.lower() in ('.cpp', '.c', '.cc', '.cxx'):
            kind = 'ClCompile'
        elif path.suffix.lower() in ('.h', '.hpp', '.inl'):
            kind = 'ClInclude'
        elif path.suffix.lower() in ('.ps1', '.py', '.gn', '.cfg', '.xml', '.res', '.txt', '.md') or path.name == 'wscript':
            kind = 'None'
        else:
            continue
        items[path.relative_to(ROOT)] = kind
for name in ['README.md', 'build-xbox.cmd', 'generate-vs2026.cmd']:
    items[Path(name)] = 'None'

filters = ET.Element(f'{{{NS}}}Project', ToolsVersion='Current')
filter_names = set()
for relative in items:
    for parent in relative.parents:
        if parent != Path('.'):
            filter_names.add(str(parent).replace('/', '\\'))
filter_group = node(filters, 'ItemGroup')
for name in sorted(filter_names):
    item = node(filter_group, 'Filter', Include=name)
    node(item, 'UniqueIdentifier', '{' + str(uuid.uuid5(uuid.NAMESPACE_URL, 'source-xbox/' + name)).upper() + '}')
item_group = node(project, 'ItemGroup')
filter_items = node(filters, 'ItemGroup')
for relative, kind in sorted(items.items()):
    include = '$(RepoRoot)' + str(relative).replace('/', '\\')
    node(item_group, kind, Include=include)
    item = node(filter_items, kind, Include=include)
    if relative.parent != Path('.'):
        node(item, 'Filter', str(relative.parent).replace('/', '\\'))
node(project, 'Import', Project=r'$(VCTargetsPath)\Microsoft.Cpp.targets')
OUT.mkdir(parents=True, exist_ok=True)
for tree, name in [(project, 'SourceXbox.vcxproj'), (filters, 'SourceXbox.vcxproj.filters')]:
    ET.indent(tree)
    ET.ElementTree(tree).write(OUT / name, encoding='utf-8', xml_declaration=True)

solution = ['Microsoft Visual Studio Solution File, Format Version 12.00',
            '# Visual Studio Version 18', 'VisualStudioVersion = 18.0.0.0',
            'MinimumVisualStudioVersion = 10.0.40219.1',
            f'Project("{{BC8A1FFA-BEE3-4634-8014-F334798102B3}}") = "Source Xbox UWP", "build\\visual-studio\\SourceXbox.vcxproj", "{GUID}"',
            'EndProject', 'Global', '\tGlobalSection(SolutionConfigurationPlatforms) = preSolution']
for configuration in ('Development', 'Release'):
    solution.append(f'\t\t{configuration}|x64 = {configuration}|x64')
solution += ['\tEndGlobalSection', '\tGlobalSection(ProjectConfigurationPlatforms) = postSolution']
for configuration in ('Development', 'Release'):
    for setting in ('ActiveCfg', 'Build.0'):
        solution.append(f'\t\t{GUID}.{configuration}|x64.{setting} = {configuration}|x64')
solution += ['\tEndGlobalSection', 'EndGlobal', '']
(ROOT / 'SourceXbox.sln').write_text('\n'.join(solution), encoding='utf-8-sig')
print(f'Generated SourceXbox.sln with {len(items)} source/resource files.')
print('Open it in Visual Studio 2026. Development skips packaging; Release creates the APPX.')
