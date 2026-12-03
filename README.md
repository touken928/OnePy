# OnePy

OnePy is a self-contained CPython 3.14 for Windows. The standard library is frozen into a single `onepy.exe`, with optional extension modules linked into the core.

## Usage

```powershell
onepy.exe script.py
onepy.exe -c "print('hello')"
onepy.exe
```

With no arguments, OnePy runs a sibling `<exe-name>.py`, `.pyw`, `.pyc`, or `.pyz` if present. Otherwise, it starts the interactive interpreter. `.pyw` runs without a console window and exits shortly after its last visible window closes.

## Configuration

By default, OnePy uses the frozen standard library, executable directory, `Lib`, `site-packages` (if present), and standard environment variables.

Create `onepy._pth` next to the executable to explicitly configure `sys.path`. Paths are relative to the file, one per line:

```text
.
Lib\site-packages
import site
```

A `._pth` file enables isolated mode and disables `site` unless `import site` is specified. The frozen standard library remains available.

Install pip using [`get-pip.py`](https://bootstrap.pypa.io/get-pip.py):

```powershell
onepy.exe get-pip.py
```

When using `onepy._pth`, include `Lib\site-packages` and `import site` to enable installed packages.

## Development

**Requirements:** Windows, Visual Studio 2022+ (x64), and Strawberry Perl.

Build OnePy:

```powershell
onepy\build.ps1
```

The script fetches externals, builds static OpenSSL and libffi, freezes the standard library, compiles CPython with built-in extensions, and links `dist\onepy.exe`. All OnePy-specific build files and entry-point code live under `onepy/`, keeping the upstream CPython diff minimal (`Modules/getpath.py` only).

### Releases and CI

Push a tag in `vYYYY.MM.DD` format (e.g. `v2026.12.02`) to trigger `.github/workflows/onepy-release.yml`, which builds and publishes `onepy.exe` with minimal release notes.

Only the OnePy release workflow is active. CPython's upstream GitHub Actions workflows have been manually disabled in the repository settings.

### Upstream synchronization

Add the CPython remote once per clone:

```bash
git remote add upstream https://github.com/python/cpython.git
```

Sync upstream changes:

```bash
git fetch upstream
git merge upstream/3.14
```

Custom changes are maintained directly on `main` and are not merged upstream.

## License

OnePy is based on CPython and distributed under the Python Software Foundation License. See `LICENSE`.
