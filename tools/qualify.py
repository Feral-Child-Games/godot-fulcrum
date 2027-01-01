#!/usr/bin/env python3
"""Keeps the names inside the add-on's classes apart from those of the project it is used in.

Godot refuses a class inside another that has the name of any class of the project, and looks for a type among the project's
classes first. So a game with a class `Wave` or `Level` would stop the add-on from loading. Therefore:
  - a class inside another starts with Fc too: `FcOutfitRecord.FcEffect`;
  - a type from inside a class is written with that class in front: `FcField.Type`, not `Type`.
Running it twice changes nothing.
  qualify.py <root> [--list]      --list prints the names inside classes and changes nothing"""
import os, re, sys

ROOT = sys.argv[1]; ADDON = os.path.join(ROOT, 'addons/fulcrum'); LIST = '--list' in sys.argv
NAME = r'[A-Za-z_]\w*'
SKIP = {'.git', '.godot', 'docs'}
files, owner, parent, inner, classes = {}, {}, {}, {}, set()      # inner: scope -> names declared there; classes: scope.name
for at, dirs, names in os.walk(ROOT):
    dirs[:] = [d for d in dirs if d not in SKIP or at != ROOT]
    for name in names:
        if name.endswith('.gd'):
            path = os.path.join(at, name); files[path] = open(path).read()


def scopes(text, top):
    """The scope of each line: the class it stands in, as it is written from outside."""
    stack, out = [(-1, top)], []
    for line in text.split('\n'):
        deep = len(line) - len(line.lstrip('\t'))
        if line.strip() and not line.strip().startswith('#'):
            while deep <= stack[-1][0]:
                stack.pop()
        out.append(stack[-1][1])
        found = re.match(r'\t*class (%s)(?: extends ([\w.]+))?' % NAME, line)
        if found:
            whole = stack[-1][1] + '.' + found[1]
            inner.setdefault(stack[-1][1], set()).add(found[1]); parent[whole] = (found[2] or '', stack[-1][1]); classes.add(whole)
            stack.append((deep, whole))
        found = re.match(r'\t*enum (%s)' % NAME, line) or re.match(r'\t*const ([A-Z][a-z]\w*) ?:?= ?[A-Z]\w+(?:\.\w+)*\s*(?:#|$)', line)     # or a short name for one
        if found and deep == stack[-1][0] + 1:                 # not in a function
            inner.setdefault(stack[-1][1], set()).add(found[1])
    return out


where = {}
for path, text in files.items():
    found = re.search(r'^(?:@abstract )?class_name (%s)' % NAME, text, re.M)
    owner[path] = found[1] if found else path
    base = re.search(r'^(?:(?:@abstract )?class_name \w+ )?extends ([\w.]+)', text, re.M)
    parent[owner[path]] = (base[1] if base else '', '')
    where[path] = scopes(text, owner[path])
ours = {owner[path] for path in files if path.startswith(ADDON)}


def lookup(name, scope, seen=()):
    """Who declares it, seen from that scope: the class itself, those it extends, the class around it."""
    if not scope or scope in seen:
        return None
    if name in inner.get(scope, ()):
        return scope
    base, around = parent.get(scope, ('', ''))
    if base and base not in parent:
        base = next((s + '.' + base for s in (around, scope.split('.')[0]) if base in inner.get(s, ())), base)
    return lookup(name, base, seen + (scope,)) or lookup(name, around, seen + (scope,))


def is_ours(scope):
    return any(scope == one or scope.startswith(one + '.') for one in ours)


def to_rename(scope, name):
    return is_ours(scope) and scope + '.' + name in classes and not name.startswith('Fc')


def spelled(scope):
    """The scope with its inner classes under their new names."""
    if scope.startswith(ADDON):
        return None                    # a script without a class name cannot be named
    parts = scope.split('.'); out = parts[0]; so_far = parts[0]
    for one in parts[1:]:
        out += '.' + ('Fc' + one if to_rename(so_far, one) else one); so_far += '.' + one
    return out


every = {name for scope, names in inner.items() if is_ours(scope) for name in names}
WORD = re.compile(r'(?<![\w.$%%&@])(%s)((?:\.%s)*)' % (NAME, NAME))
TYPE_BEFORE = re.compile(r'(?::|->|\bas|\bis|\bis not|\bextends|\bin|\[|, ?)\s*$')
CUT = re.compile(r'("""(?:.|\n)*?"""|&?\^?"(?:\\.|[^"\\\n])*"|\'(?:\\.|[^\'\\\n])*\'|#[^\n]*)')
changed = 0


def renamed(whole):
    """`A.B.c` with each inner class of ours under its new name; the first part is a class of the project."""
    parts = whole.split('.'); scope = parts[0]; out = parts[0]
    for i, one in enumerate(parts[1:], 1):
        by = lookup(one, scope)
        if not by:
            return '.'.join([out] + parts[i:])
        out += '.' + ('Fc' + one if to_rename(by, one) else one)
        scope = by + '.' + one
    return out


for path, text in files.items():
    in_addon = path.startswith(ADDON)
    new, at = [], 0
    for piece in CUT.split(text):
        line = text.count('\n', 0, at)
        if piece.startswith(('"', "'", '&"', '^"')):
            new.append(piece)
        elif piece.startswith('#'):
            new.append(re.sub(r'\bFc\w+(?:\.\w+)+', lambda m: renamed(m[0]), piece))
        else:
            def one(found):
                first, rest = found[1], found[2]
                if first in parent and not first.startswith(ROOT):
                    return renamed(found[0])
                here = where[path][min(line + piece.count('\n', 0, found.start()), len(where[path]) - 1)]
                before = piece[:found.start()]
                if re.search(r'\b(class|enum)\s+$', before):
                    return ('Fc' + first if before.rstrip().endswith('class') and to_rename(here, first) else first) + rest
                if first not in every:
                    return found[0]
                by = lookup(first, here)
                if not by or not is_ours(by):
                    return found[0]
                whole = by + '.' + first + rest
                called = renamed(whole)[len(renamed(by)) + 1:] if not by.startswith(ROOT) else ('Fc' if to_rename(by, first) else '') + first + rest
                front = spelled(by)
                is_type = re.search(TYPE_BEFORE, before) and by + '.' + first not in classes
                return front + '.' + called if in_addon and front and is_type and not first.isupper() else called
            new.append(WORD.sub(one, piece))
        at += len(piece)
    new = ''.join(new)
    if new != text:
        changed += 1
        if not LIST:
            open(path, 'w').write(new)
if not LIST:            # pages that show code
    for at, dirs, names in os.walk(ROOT):
        dirs[:] = [d for d in dirs if d not in SKIP or at != ROOT]
        for name in names:
            if name.endswith('.md'):
                path = os.path.join(at, name); text = open(path).read()
                new = re.sub(r'\bFc\w+(?:\.\w+)+', lambda m: renamed(m[0]), text)
                if new != text:
                    open(path, 'w').write(new)
print('%d names inside classes, %d scripts %s' % (len(every), changed, 'to change' if LIST else 'changed'), file=sys.stderr)
if LIST:
    print(' '.join(sorted(every)))
