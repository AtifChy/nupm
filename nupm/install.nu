use utils/collections.nu sync-autoload
use utils/completions.nu complete-registries
use utils/dirs.nu [ nupm-home-prompt tmp-dir ]
use utils/installed.nu record-installed
use utils/installer.nu [ install-path fetch-package git-clone ]
use utils/misc.nu resolve-git-url
use std/assert

# Install a nupm package
#
# Installation consists of two parts:
# 1. Fetching the package (if the package is online)
# 2. Installing the package (build action, if any; copy files to install location)
@example "Install a package directly from GitHub shorthand" { nupm install nushell/foo }
@example "Install a package directly from a git URL" { nupm install https://github.com/nushell/foo.git }
export def main [
    package  # Name, path, or link to the package
    --registry: string@complete-registries  # Which registry to use (either a name
                                            # in $env.NUPM_REGISTRIES or a path)
    --pkg-version(-v): string  # Package version to install
    --path  # Install package from a directory with nupm.nuon given by 'name'
    --force(-f)  # Overwrite already installed package
    --no-confirm  # Allows to bypass the interactive confirmation, useful for scripting
    --git # Force treating package as a git repository (URLs and owner/repo shorthands are auto-detected)
    --branch: string # Branch or tag name to pull
    --autoload # Load installed script or module automatically via autoload.nu
]: nothing -> nothing {
    if not (nupm-home-prompt --no-confirm=$no_confirm) {
        return
    }

    if $path {
        assert ($pkg_version == null) "Use only --path or --pkg-version, not both" --error-label={text: "invalid_arguments", span:(metadata $path | get span)}
        let installed_pkg = install-path $package --force=$force
        record-installed $installed_pkg --source path --path $package --autoload=$autoload
    } else {
        let resolved_git_url = if $git or ($registry == null) {
            resolve-git-url ($package | into string)
        } else {
            null
        }
        if $git or $resolved_git_url != null {
            let git_url = ($resolved_git_url | default ($package | into string))
            let pkg_dir = git-clone $git_url --branch=$branch --directory=(tmp-dir git-clone --ensure)
            let installed_pkg = install-path $pkg_dir --force=$force
            record-installed $installed_pkg --source git --url $git_url --branch $branch --autoload=$autoload
        } else {
            let fetched = fetch-package $package --registry $registry --version $pkg_version
            let installed_pkg = install-path $fetched.path --force=$force
            record-installed $installed_pkg --source registry --registry $registry --autoload=$autoload
        }
    }

    sync-autoload
}
