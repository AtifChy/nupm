# Shared package fetching, cloning, and installation helpers

use std/log
use std/assert

use dirs.nu [ cache-dir module-dir script-dir tmp-dir PACKAGE_FILENAME ]
use log.nu [throw-error]
use misc.nu [hash-fn url]
use package.nu open-package-file
use registry.nu search-package
use version.nu filter-by-version

# Install list of scripts into a directory
#
# Input: Scripts taken from 'nupm.nuon'
def install-scripts [
    pkg_dir: path        # Package directory
    scripts_dir: path    # Target directory where to install
    --force(-f)          # Overwrite already installed scripts
]: [list<path> -> nothing] {
    each {|script|
        let src_path = $pkg_dir | path join $script

        (
            assert (($src_path | path type) == file)
            $"Script ($src_path) does not exist"
            --error-label={text: "script_missing", span:(metadata $src_path | get span)}
        )
        (
            assert ($force
                    or (
                        $scripts_dir
                        | path join ($script | path basename)
                        | path type
                    ) != file
                )
            $"Script ($src_path) is already installed in ($scripts_dir). Use `--force` to override the package."
            --error-label={text: "already_installed", span:(metadata $src_path | get span)}
        )

        log debug $"installing script `($src_path)` to `($scripts_dir)`"
        cp $src_path $scripts_dir
    }

    null
}

# Install package from a directory containing 'nupm.nuon'
export def install-path [
    pkg_dir: path      # Directory (hopefully) containing 'nupm.nuon'
    --force(-f)        # Overwrite already installed package
]: nothing -> record {
    let pkg_dir = $pkg_dir | path expand

    let package = open-package-file $pkg_dir

    log info $"installing package ($package.name)"

    match $package.type {
        "module" => {
            let mod_dir = $pkg_dir | path join $package.name

            if ($mod_dir | path type) != dir {
                throw-error "invalid_module_package" (
                    $"Module package '($package.name)' does not"
                    + $" contain directory '($package.name)'"
                )
            }

            let module_dir = module-dir --ensure
            let destination = $module_dir | path join $package.name

            if $force {
                rm --recursive --force $destination
            }

            if ($destination | path type) == dir {
                throw-error "package_already_installed" (
                    $"Package ($package.name) is already installed in"
                    + $" ($destination). Use `--force` to override the package"
                )
            }

            cp --recursive $mod_dir $module_dir

            if $package.scripts? != null {
                log debug $"installing scripts for package ($package.name)"

                $package.scripts
                | install-scripts $pkg_dir (script-dir --ensure) --force=$force
            }
        },
        "script" => {
            log debug $"installing scripts for package ($package.name)"

            [ ($pkg_dir | path join $"($package.name).nu") ]
            | append ($package.scripts? | default [])
            | install-scripts $pkg_dir (script-dir --ensure) --force=$force
        },
        "custom" => {
            let build_file = $pkg_dir | path join "build.nu"
            if not ($build_file | path exists) {
                let text = "package uses a custom install but no `build.nu` has"
                        + " been found"
                (throw-error
                    "invalid_package_file"
                    $text
                    --span (metadata $pkg_dir | get span))
            }

            let tmp_dir = tmp-dir build --ensure

            do {
                cd $tmp_dir
                ^$nu.current-exe $build_file ($pkg_dir | path join $PACKAGE_FILENAME)
            }

            rm -rf $tmp_dir
        },
        _ => {
            let text = $"expected `$.type` to be one of [module, script,"
                + " custom], got ($package.type)"
            (throw-error
                "invalid_package_file"
                $text
                --span (metadata $pkg_dir | get span))
        },
    }

    $package
}


# Downloads a package and returns its downloaded path
def download-pkg [
    pkg: record<
        name: string,
        version: string,
        path: any,
        type: string,
        info: any,
    >
]: nothing -> path {
    # TODO: Add some kind of hashing to check that files really match
    (
        assert ([string,nothing] | any {|| $in == ($pkg.path | describe)})
        "Package path must be a string or null"
        --error-label={text: "invalid_arguments", span:(metadata $pkg.path | get span)}
    )
    (
        assert ($pkg.type == 'git')
        "Downloading non-git packages is not supported yet"
        --error-label={text: "invalid_arguments", span:(metadata $pkg.type | get span)}
    )
    let cache_dir = cache-dir --ensure
    cd $cache_dir

    let git_dir = $cache_dir | path join git
    mkdir $git_dir
    cd $git_dir

    let repo_name = $pkg.info.url | url stem
    let url_hash = $pkg.info.url | hash-fn # in case of git repo name collision
    let clone_dir = $'($repo_name)-($url_hash)-($pkg.info.revision)'

    let pkg_dir = if $pkg.path == null {
        $env.PWD | path join $clone_dir
    } else {
        $env.PWD | path join $clone_dir $pkg.path
    }

    if ($pkg_dir | path exists) {
        print $'Package ($pkg.name) found in cache'
        return $pkg_dir
    }

    try {
        git-clone $pkg.info.url --revision=$pkg.info.revision --directory=$clone_dir
    } catch {
        throw-error $'Error cloning repository ($pkg.info.url)'
    }
    (
        assert ($pkg_dir | path exists)
        $'Package path ($pkg.path) does not exist in cloned repository'
        --error-label={text: "path_missing", span:(metadata $pkg_dir | get span)}
    )

    $pkg_dir
}

# Fetch a package from a registry
export def fetch-package [
    package: string  # Name of the package
    --registry: string  # Which registry to use
    --version: string  # Package version to install (string or null)
    --refresh  # Bypass cached remote registry index
]: nothing -> record<path: path, version: string, name: string> {
    let regs = search-package $package --registry $registry --exact-match --refresh=$refresh

    (
        assert ($regs | is-not-empty)
        $'Package ($package) not found in any registry'
        --error-label={text: "registry_not_found", span:(metadata $regs| get span)}
    )
    (
        assert (($regs | length) == 1)
        $'Multiple registries contain package ($package)'
        --error-label={text: "multiple_registries_found", span:(metadata $regs| get span)}
    )
    # Now, only one registry contains the package
    let reg = $regs | first
    let pkgs = $reg.pkgs | filter-by-version $version

    let pkg = try {
        $pkgs | last
    } catch {
        throw-error $'No package matching version `($version)`'
    }

    (
        assert (not $pkg.hash_mismatch)
        $'Content of package file ($pkg.path) does not match expected hash'
        --error-label={text: "hash_mismatch", span:(metadata $pkg.hash_mismatch| get span)}
    )

    print $pkg

    let pkg_dir = if $pkg.type == 'git' {
        download-pkg $pkg
    } else {
        # local package path is relative to the registry file (absolute paths
        # are discouraged but work)
        if $pkg.path == null {
            $reg.registry_path | path dirname
        } else {
            $reg.registry_path | path dirname | path join (if $pkg.path == "." { "" } else { $pkg.path })
        }
    }

    {
        path: $pkg_dir
        version: $pkg.version
        name: $pkg.name
    }
}

# Fetch a package from a git repository (clone into a temp-directory)
export def git-clone [
    package: string               # Git URL
    --branch: string              # Branch or tag name
    --directory: path             # Target directory to clone into
    --revision: string            # Revision to checkout to
]: nothing -> path {
    (
        assert (($directory | path type | default 'dir') == 'dir')
        $"Target directory ($directory) is not a directory"
        --error-label={text: "invalid_arguments", span:(metadata $directory| get span)}
    )
    (
        assert (not (
            [$revision,$branch]
            | all {|| $in | is-not-empty}))
        "You must specify only one of --branch or --revision"
        --error-label={text: "invalid_arguments", span:(metadata $branch| get span)}
    )

    let depth = ($env.NUPM_GIT_CLONE_DEPTH? | default 1)
    mut clone_args = ["clone", $package]

    if ($revision | is-empty) {
        $clone_args = ($clone_args | append [$"--depth=($depth)"])
    }

    if ($branch | is-not-empty) {
        $clone_args = ($clone_args | append [$"--branch=($branch)"])
    }

    if ($env.NUPM_GIT_CLONE_ARGS? | length) > 0 {
        $clone_args = ($clone_args | append $env.NUPM_GIT_CLONE_ARGS?)
    }

    $clone_args = ($clone_args | append [$directory])
    try {
        git ...$clone_args
    } catch {
        throw-error $'Error cloning repository ($package)'
    }

    if ($revision | is-not-empty) {
        {
            cd $directory
            try {
                git checkout $revision
            } catch {
                throw-error $'Error checking out revision ($revision)'
            }
        }
    }
    return $directory
}
