"""Generate OnePy's frozen stdlib sources under build/onepy/.

Uses upstream Tools/build/freeze_modules.py without modifying any tracked
upstream files, and auto-discovers stdlib modules from Lib/.
"""

import ntpath
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(ROOT, 'build', 'onepy')

# Top-level Lib/ entries excluded from embeddable builds (matches Windows embed layout).
EXCLUDE = {
    '__hello__',
    '__phello__',
    'ensurepip',
    'idlelib',
    'test',
    'tkinter',
    'turtle',
    'turtledemo',
    'venv',
}


def write_if_changed(path, content):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    if os.path.exists(path):
        with open(path, encoding='utf-8') as f:
            if f.read() == content:
                return False
    with open(path, 'w', encoding='utf-8', newline='\n') as f:
        f.write(content)
    return True


def discover_stdlib_specs(lib_dir, base_names):
    specs = []
    for entry in sorted(os.scandir(lib_dir), key=lambda e: e.name):
        name = entry.name
        if name == '__pycache__':
            continue
        if entry.is_file() and name.endswith('.py'):
            mod = name[:-3]
            if mod not in EXCLUDE and mod not in base_names and mod.isidentifier():
                specs.append(mod)
        elif entry.is_dir() and os.path.exists(os.path.join(entry.path, '__init__.py')):
            if name not in EXCLUDE and name.isidentifier():
                specs.append(f'<{name}.**.*>')
    return specs


def build_frozen_c(freeze_modules, modules):
    headerlines = [
        f'#include "frozen_modules/{os.path.basename(src.frozenfile)}"'
        for src in freeze_modules._iter_sources(modules)
    ]

    bootstraplines = []
    stdliblines = []
    testlines = []
    aliaslines = []
    indent = '    '
    lastsection = None

    for mod in modules:
        if mod.isbootstrap:
            lines = bootstraplines
        elif mod.section == freeze_modules.TESTS_SECTION:
            lines = testlines
        else:
            lines = stdliblines
            if mod.section != lastsection:
                if lastsection is not None:
                    lines.append('')
                lines.append(f'/* {mod.section} */')
            lastsection = mod.section

        pkg = 'true' if mod.ispkg else 'false'
        size = f'(int)sizeof({mod.symbol})'
        lines.append(f'{{"{mod.name}", {mod.symbol}, {size}, {pkg}}},')

        if mod.isalias:
            if not mod.orig:
                entry = f'{{"{mod.name}", NULL}},'
            elif mod.source.ispkg:
                entry = f'{{"{mod.name}", "<{mod.orig}"}},'
            else:
                entry = f'{{"{mod.name}", "{mod.orig}"}},'
            aliaslines.append(indent + entry)

    for lines in (bootstraplines, stdliblines, testlines):
        if lines and not lines[0]:
            del lines[0]
        for i, line in enumerate(lines):
            if line:
                lines[i] = indent + line

    with open(freeze_modules.FROZEN_FILE, encoding='utf-8') as f:
        lines = f.readlines()

    replace = freeze_modules.replace_block
    lines = replace(lines, '/* Includes for frozen modules: */', '/* End includes */', headerlines, freeze_modules.FROZEN_FILE)
    lines = replace(lines, 'static const struct _frozen bootstrap_modules[] =', '/* bootstrap sentinel */', bootstraplines, freeze_modules.FROZEN_FILE)
    lines = replace(lines, 'static const struct _frozen stdlib_modules[] =', '/* stdlib sentinel */', stdliblines, freeze_modules.FROZEN_FILE)
    lines = replace(lines, 'static const struct _frozen test_modules[] =', '/* test sentinel */', testlines, freeze_modules.FROZEN_FILE)
    lines = replace(lines, 'const struct _module_alias aliases[] =', '/* aliases sentinel */', aliaslines, freeze_modules.FROZEN_FILE)
    return ''.join(lines)


def build_frozen_props(freeze_modules, modules, base_sources):
    lines = [
        '<?xml version="1.0" encoding="utf-8"?>',
        '<Project xmlns="http://schemas.microsoft.com/developer/msbuild/2003">',
        '  <ItemGroup>',
    ]
    for src in freeze_modules._iter_sources(modules):
        if src.frozenid in base_sources:
            continue
        pyfile = freeze_modules.relpath_for_windows_display(src.pyfile, ROOT)
        header = freeze_modules.relpath_for_windows_display(src.frozenfile, ROOT)
        intfile = ntpath.splitext(ntpath.basename(header))[0] + '.g.h'
        lines.append(f'    <None Include="$(PySourcePath){pyfile}">')
        lines.append(f'      <ModName>{src.frozenid}</ModName>')
        lines.append(f'      <IntFile>$(IntDir){intfile}</IntFile>')
        lines.append(f'      <OutFile>$(GeneratedFrozenModulesDir){header}</OutFile>')
        lines.append('    </None>')
    lines.append('  </ItemGroup>')
    lines.append('</Project>')
    return '\n'.join(lines) + '\n'


def main():
    sys.path.insert(0, os.path.join(ROOT, 'Tools', 'build'))
    import freeze_modules

    base_modules = list(freeze_modules.parse_frozen_specs())
    base_names = {m.name for m in base_modules}
    base_sources = {s.frozenid for s in freeze_modules._iter_sources(base_modules)}

    specs = discover_stdlib_specs(freeze_modules.STDLIB_DIR, base_names)
    freeze_modules.FROZEN.append(('stdlib - all', specs))

    # Deduplicate modules (e.g. importlib.util/machinery appear in both base and <importlib.**.*>).
    seen_names = set()
    modules = []
    for mod in freeze_modules.parse_frozen_specs():
        if mod.name not in seen_names:
            seen_names.add(mod.name)
            modules.append(mod)

    frozen_c_path = os.path.join(OUT_DIR, 'frozen.c')
    props_path = os.path.join(OUT_DIR, 'frozen_modules.props')

    c_changed = write_if_changed(frozen_c_path, build_frozen_c(freeze_modules, modules))
    p_changed = write_if_changed(props_path, build_frozen_props(freeze_modules, modules, base_sources))

    extra = sum(1 for s in freeze_modules._iter_sources(modules) if s.frozenid not in base_sources)
    print(f'Frozen stdlib: {len(modules)} modules ({extra} extra) '
          f'[frozen.c: {"updated" if c_changed else "unchanged"}, '
          f'props: {"updated" if p_changed else "unchanged"}]')


if __name__ == '__main__':
    main()
