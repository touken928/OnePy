OnePy
=====

OnePy is a custom CPython 3.14 build that produces a single, self-contained
Windows executable. The standard library is frozen into the interpreter, the
optional extension modules are linked into the core, and the result is
compressed with UPX.

Features
--------

- One executable: ``onepy-<yyyymmdd>.exe``
- Full standard library frozen into the binary
- Built-in ``ssl``, ``sqlite3``, ``ctypes``, ``hashlib``, ``decimal``,
  ``zstd``, ``asyncio``, ``multiprocessing``, and more
- Static OpenSSL, libffi, SQLite, liblzma, and zlib-ng
- No external DLLs beyond Windows system libraries
- UPX-compressed release artifacts

Build
-----

Requirements: Windows, Visual Studio 2022+ (x64), Strawberry Perl, and UPX.

::

    PCbuild\build-onepy.ps1

The script fetches externals, builds the static dependencies, builds CPython,
freezes the standard library, links the core into ``python.exe``, and writes::

    dist\onepy-<yyyymmdd>.exe

Releases
--------

Push a tag in ``vYYYY.MM.DD`` format (for example ``v2026.12.02``).
``.github/workflows/onepy-release.yml`` builds ``onepy-20261202.exe`` and
publishes it with minimal release notes containing the Python version, tag,
commit, and asset name.

Tracking upstream
-----------------

Remote configuration is local to each clone. On a new machine, add the
upstream remote once:

::

    git remote add upstream https://github.com/python/cpython.git
    git fetch upstream

Then sync:

::

    git fetch upstream
    git merge upstream/3.14

Custom changes live directly on ``main`` and are not merged upstream.

License
-------

OnePy is based on CPython and is distributed under the Python Software
Foundation License. See ``LICENSE``.
