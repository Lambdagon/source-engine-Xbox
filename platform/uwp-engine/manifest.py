"""Collect original Waf target source lists without changing the desktop build."""
import argparse
import ast
import json
import os
import importlib.util
from pathlib import Path
from types import SimpleNamespace

ROOT = Path(__file__).resolve().parents[2]


class Environment(SimpleNamespace):
    def __getattr__(self, name):
        if name.startswith(('INCLUDES_', 'LIB_', 'DEFINES')):
            return []
        return False

    def append_unique(self, name, values):
        existing = getattr(self, name)
        setattr(self, name, list(dict.fromkeys(list(existing) + values)))


def collect(module, gles=False):
    path = ROOT / module
    tree = ast.parse((path / 'wscript').read_text(encoding='utf-8-sig'))
    env = Environment(DEST_OS='win32', DEST_CPU='amd64', SDL=gles, GL=gles, TOGLES=gles, UWP=True,
                      DEDICATED=False, BUILD_SDK=False, BUILD_GAMES=['hl2'], GAMES='hl2', PREFIX='',
                      SUBPROJECT_PATH=[str(path)], DEFINES=['WIN32', '_WIN32', 'WIN64'], CFLAGS=[], LINKFLAGS=[])
    targets = []

    def target(kind, **values):
        values['kind'] = kind
        values['defines'] = list(env.DEFINES) + values.get('defines', [])
        values['source'] = [str((path / value).resolve().relative_to(ROOT)).replace('\\', '/')
                            for value in values['source']]
        values['includes'] = [str((path / value).resolve()) for value in values.get('includes', [])]
        targets.append(values)

    def define(key, value):
        if isinstance(value, list):
            value = json.dumps(' '.join(value))
        env.append_unique('DEFINES', [f'{key}={value}'])
    conf = SimpleNamespace(env=env, options=env, define=define)
    bld = SimpleNamespace(env=env,
                          stlib=lambda **values: target('static', **values),
                          shlib=lambda **values: target('shared', **values),
                          program=lambda **values: target('program', **values),
                          get_taskgen_count=lambda: 0)
    # Run only repository build/configure functions and simple module constants.
    nodes = [node for node in tree.body if isinstance(node, ast.FunctionDef) and node.name in ('build', 'configure')]
    constants = [node for node in tree.body if isinstance(node, ast.Assign) and
                 any(isinstance(t, ast.Name) and t.id in ('PROJECT_NAME', 'top', 'games') for t in node.targets)]
    namespace = {'os': os, '__file__': str(path / 'wscript')}
    if module in ('game/client', 'game/server'):
        spec = importlib.util.spec_from_file_location('vpc_parser', ROOT / 'scripts/waifulib/vpc_parser.py')
        parser = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(parser)
        namespace['vpc_parser'] = parser
    exec(compile(ast.Module(body=constants + nodes, type_ignores=[]), str(path / 'wscript'), 'exec'), namespace)
    if 'configure' in namespace:
        namespace['configure'](conf)
    previous_directory = os.getcwd()
    try:
        os.chdir(path)
        namespace['build'](bld)
    finally:
        os.chdir(previous_directory)
    return targets


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output', type=Path, required=True)
    parser.add_argument('--gles', action='store_true', help='Select the SDL/OpenGL ES renderer source paths.')
    parser.add_argument('modules', nargs='+')
    args = parser.parse_args()
    result = {module: collect(module, args.gles) for module in args.modules}
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(result, indent=2) + '\n', encoding='utf-8')
    print(f'Collected {sum(len(t["source"]) for ts in result.values() for t in ts)} original source entries.')
