# nupm - Nushell package manager

## Table of content
- [*installation*](#recycle-installation-toc)
- [*configuration*](#gear-configuration-toc)
- [*usage*](#rocket-usage-toc)
  - [*commands overview*](#commands-overview-toc)
  - [*install a package*](#install-a-package-toc)
  - [*update a package*](#update-a-package-toc)
  - [*manage script collections (e.g. `nu_scripts`)*](#manage-script-collections-eg-nu_scripts-toc)
  - [*list and uninstall packages*](#list-and-uninstall-packages-toc)
  - [*define a package*](#define-a-package-toc)
- [*running a test suite*](#test_tube-running-a-test-suite-toc)
  - [*run the tests*](#run-the-tests-of-nupm-toc)
- [*design*](#memo-design-of-nupm-toc)

:warning: **This project is in an experimentation stage and not intended for serious use!** :warning:

## :recycle: installation [[toc](#table-of-content)]
> **Important**
> `nupm` is tested against Nushell `0.118.0`. Some features may require recent Nushell versions.

Clone the repository into `$nu.cache-dir`, load it into the current session, and run `nupm init` (run the `git clone` line first so the directory exists before Nushell parses `use`):

```nushell
git clone https://github.com/AtifChy/nupm.git ($nu.cache-dir | path join nupm)
```

```nushell
const _nupm = ($nu.cache-dir | path join nupm nupm); use $_nupm; nupm init
```

To try `nupm` temporarily for a single session without running `nupm init`:

```nushell
const _nupm = ($nu.cache-dir | path join nupm nupm); use $_nupm
# or as an overlay (removable with `overlay hide _nupm`):
const _nupm = ($nu.cache-dir | path join nupm nupm); overlay use $_nupm --prefix
```

> **Note**
> `nupm init` handles setting up `nupm` itself (directories, `registry_index.nuon`, `autoload.nu`, copying `nupm` into `$env.NUPM_HOME/modules/nupm`, and writing your shell autoload script). `nupm install` is for installing packages.

## :gear: configuration [[toc](#table-of-content)]
The easiest way to set up `nupm` is to run:

```nushell
nupm init
```

This creates the `NUPM_HOME` directories, initializes `registry_index.nuon` and `autoload.nu`, copies `nupm` into `modules/nupm`, updates your current session environment, and writes an autoload script (in `$nu.user-autoload-dirs`) so `nupm` and your enabled collection items load automatically in new Nushell sessions.

To inspect or manually add the setup snippet to your config instead of writing any files:

```nushell
nupm init --print
```

You can also customize paths with `--home <path>`, `--output <path>`, or overwrite existing files with `--force`.

Manual configuration is still supported via `$env.NUPM_HOME`, `$env.NU_LIB_DIRS`, and `$env.PATH`, e.g.:

```nushell
# env.nu

$env.NUPM_HOME = ($env.XDG_DATA_HOME | path join "nupm")
$env.NU_LIB_DIRS = ($env.NU_LIB_DIRS? | default [] | append ($env.NUPM_HOME | path join "modules") | uniq)
$env.PATH = ($env.PATH | prepend ($env.NUPM_HOME | path join "scripts") | uniq)
```

## :rocket: usage [[toc](#table-of-content)]

Nupm can install modules, scripts, and custom packages (using a `build.nu` file), as well as manage large script collections such as `nushell/nu_scripts`.

### commands overview [[toc](#table-of-content)]

| Command | Description |
| :--- | :--- |
| `nupm init` | Set up `NUPM_HOME`, `registry_index.nuon`, `autoload.nu`, and shell autoloading |
| `nupm install <pkg>` | Install from a registry, GitHub `owner/repo` shorthand, git URL, or `--path` |
| `nupm update [pkg]` | Update a package, git repo, or all tracked packages and collections |
| `nupm collection` | Manage script collections (`add`, `list`, `enable`, `disable`, `update`, `remove`) |
| `nupm list` | List installed packages and enabled collection items |
| `nupm uninstall <pkg>` | Uninstall a tracked package or disable an enabled collection item |
| `nupm search <query>` | Search configured registries |
| `nupm registry` | Manage registries (`list`, `describe`, `add`, `remove`, `set-url`, `rename`, `init`) |
| `nupm status [path]` | Inspect package metadata and files |
| `nupm publish <reg>` | Publish a package entry to a local registry |
| `nupm test [filter]` | Run a package's `tests/` suite |

### install a package [[toc](#table-of-content)]

GitHub `owner/repo` shorthands and git URLs are auto-detected and cloned automatically (no `--git` flag required):

```nushell
nupm install nushell/foo
```

Automatically load an installed script or module in new shells via `$env.NUPM_HOME/autoload.nu` (scripts use `source`, modules use `use ... *`):

```nushell
nupm install nushell/foo --autoload
# or toggle later:
nupm update foo --autoload
nupm update foo --no-autoload
```

With a specific branch or tag:

```nushell
nupm install nushell/foo --branch main
```

From a full git URL:

```nushell
nupm install https://github.com/nushell/foo.git
```

From a configured registry:

```nushell
nupm install foo
```

Or from a local directory:

```nushell
git clone https://github.com/nushell/foo.git
nupm install foo --path
```

### update a package [[toc](#table-of-content)]

Update all installed packages and registered collections tracked by `nupm`:

```nushell
nupm update
```

Update a specific installed package:

```nushell
nupm update foo
```

Or update directly from a GitHub shorthand or git URL:

```nushell
nupm update nushell/foo
```

### manage script collections (e.g. `nu_scripts`) [[toc](#table-of-content)]

Large monorepos like `nushell/nu_scripts` can be cloned once as a collection so you can selectively enable aliases, custom completions, modules, and packaged subdirectories:

```nushell
# Clone the collection once into $env.NUPM_HOME/collections/nu_scripts
nupm collection add nushell/nu_scripts

# Browse items (optionally filter by category or enabled status)
nupm collection list nu_scripts
nupm collection list nu_scripts --category custom-completions
nupm collection list nu_scripts --enabled

# Enable specific items (aliases & completions are added to $env.NUPM_HOME/autoload.nu)
nupm collection enable nu_scripts custom-completions/cargo aliases/git

# Optional autoload overrides:
# - skip autoload for aliases/completions with --no-autoload
# - opt modules/* into autoload with --autoload
nupm collection enable nu_scripts custom-completions/cargo --no-autoload
nupm collection enable nu_scripts modules/sample_mod --autoload

# Customize an item locally via copy-on-edit override (keeps upstream clone clean)
nupm collection edit nu_scripts aliases/git
nupm collection edit nu_scripts aliases/git --path
nupm collection edit nu_scripts aliases/git --diff
nupm collection edit nu_scripts aliases/git --reset

# Disable, update, or remove a collection
nupm collection disable nu_scripts aliases/git
nupm collection update nu_scripts
nupm collection remove nu_scripts
```

> If you already ran `nupm init` previously, re-run `nupm init --force` once so your shell autoloads `$env.NUPM_HOME/autoload.nu`.

### list and uninstall packages [[toc](#table-of-content)]

```nushell
nupm list
nupm list --collections
nupm uninstall foo
nupm uninstall custom-completions/cargo
```

### define a package [[toc](#table-of-content)]

In order to use a module-based package with Nupm, a directory should be structured similar to the following `foo` module:

- `foo/`
    - `mod.nu`
    - (other scripts and modules)
- `nupm.nuon`

The `nupm.nuon` file is a metadata file that describes the package. It should contain the following fields:

```nushell
{
    name: "foo"
    version: "0.1.0"
    description: "A package that demonstrates use of Nupm"
    type: "module"
    license: "MIT"
}
```

Nupm also supports other types of packages. See [Project Structure](https://github.com/nushell/nupm/blob/main/docs/design/README.md#project-structure-toc) for more details.

## :test_tube: running a test suite [[toc](#table-of-content)]
as it is done in Nupm, one can define tests in a project and run them with the `nupm test` command:
- create a Nushell package with a `nupm.nuon` file, let's call this example package `package`
- create a `tests/` directory next to the `package/` directory
- `tests/` is a regular Nushell directory module, put a `mod.nu` there and any structure you want
- import definitions from the package with something like
```nushell
use ../package/foo/bar.nu [baz, brr]
```
- all the commands defined in the `tests/` module and `export`ed will run as tests
- from the root of the repo, run `nupm test`

### run the tests of Nupm [[toc](#table-of-content)]
from the root of Nupm, run
```nushell
nupm test
```
you should see something like
```
Testing package /home/amtoine/documents/repos/github.com/amtoine/nupm
tests install-module ... SUCCESS
tests install-script ... SUCCESS
tests install-custom ... SUCCESS
Ran 3 tests. 3 succeeded, 0 failed.
```

## :memo: design of `nupm` [[toc](#table-of-content)]
please have a look at [the design document](docs/design/README.md)
