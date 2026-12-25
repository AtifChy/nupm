# nupm - Nushell package manager

## Table of content
- [*installation*](#recycle-installation-toc)
- [*configuration*](#gear-configuration-toc)
- [*usage*](#rocket-usage-toc)
  - [*install a package*](#install-a-package-toc)
  - [*update a package*](#update-a-package-toc)
  - [*define a package*](#define-a-package-toc)
- [*running a test suite*](#test_tube-running-a-test-suite-toc)
  - [*run the tests*](#run-the-tests-of-Nupm-toc)
- [*design*](#memo-design-of-nupm-toc)

:warning: **This project is in an experimentation stage and not intended for serious use!** :warning:

## :recycle: installation [[toc](#table-of-content)]
> **Important**
> `nupm` might use the latest Nushell language features that have not been released in the latest version yet.
> If that is the case, consider building Nushell from the `main` branch, or installing the [nightly build](https://github.com/nushell/nightly).

`nupm` is a module. Download the repository and treat the [`nupm`](https://github.com/nushell/nupm/tree/main/nupm`) directory as a module. For example:
* `use nupm/`
* `overlay use nupm/ --prefix`

Both of the above commands will make `nupm` and all its subcommands available in your current scope. `overlay use` will allow you to `overlay hide` the `nupm` overlay when you don't need it.

> **Note**
> `nupm` is able to install itself: from outside the root of your local copy of `nupm`, run
> ```nushell
> use nupm/nupm
> nupm install nupm --force --path
> ```

## :gear: configuration [[toc](#table-of-content)]
The easiest way to set up `nupm` is to run:

```nushell
nupm init
```

This creates the `NUPM_HOME` directories, initializes `registry_index.nuon`, copies `nupm` into `modules/nupm`, updates your current session environment, and writes an autoload script (in `$nu.user-autoload-dirs`) so `nupm` loads automatically in new Nushell sessions.

To inspect or manually add the setup snippet to your config instead of writing any files:

```nushell
nupm init --print
```

You can also customize the location with `--home <path>`, `--output <path>`, or overwrite existing files with `--force`.

Manual configuration is still supported via `$env.NUPM_HOME`, `$env.NU_LIB_DIRS`, and `$env.PATH`, e.g.
```nushell
# env.nu

$env.NUPM_HOME = ($env.XDG_DATA_HOME | path join "nupm")
```

Because Nupm will install modules and scripts in `{{nupm-home}}/modules/` and `{{nupm-home}}/scripts/` respectively, add these paths to `$env.NU_LIB_DIRS` and `$env.PATH`, e.g.:
```nushell
# env.nu

$env.NU_LIB_DIRS = [
    ...
    ($env.NUPM_HOME | path join "modules")
]

$env.PATH = (
    $env.PATH
        | split row (char esep)
        | ....
        | prepend ($env.NUPM_HOME | path join "scripts")
        | uniq
)
```

## :rocket: usage [[toc](#table-of-content)]

Nupm can install different types of packages, such as modules and scripts. It also provides a mechanism for a custom installation using a `build.nu` file.

As an illustrative example, the following demonstrates use of a fictional `foo` module-based package.

### install a package [[toc](#table-of-content)]

GitHub `owner/repo` shorthands and git URLs are auto-detected and cloned automatically (no `--git` flag required):

```nushell
nupm install nushell/foo
```

or

```nushell
nupm install https://github.com/nushell/foo.git
```

or from a local directory:

```nushell
git clone https://github.com/nushell/foo.git
nupm install foo --path
```

### update a package [[toc](#table-of-content)]

Update all installed packages tracked by `nupm`:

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

### manage script collections (e.g. `nu_scripts`)

Large monorepos like `nushell/nu_scripts` can be cloned once as a collection so you can selectively enable aliases, custom completions, modules, and packaged subdirectories:

```nushell
# Clone the collection once into $env.NUPM_HOME/collections/nu_scripts
nupm collection add nushell/nu_scripts

# Browse items (optionally filter by category or enabled status)
nupm collection list nu_scripts
nupm collection list nu_scripts --category custom-completions

# Enable specific items (aliases & completions are added to $env.NUPM_HOME/autoload.nu)
nupm collection enable nu_scripts custom-completions/cargo aliases/git

# Disable or update items later
nupm collection disable nu_scripts aliases/git
nupm collection update nu_scripts
```

> If you already ran `nupm init` previously, re-run `nupm init --force` once so your shell autoloads `$env.NUPM_HOME/autoload.nu`.

### list and uninstall packages

```nushell
nupm list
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
