use utils/collections.nu [ open-collections update-all-collections sync-autoload ]
use utils/completions.nu [ complete-installed complete-registries ]
use utils/dirs.nu [ nupm-home-prompt tmp-dir ]
use utils/installed.nu [ open-installed record-installed ]
use utils/installer.nu [ install-path fetch-package git-clone ]
use utils/log.nu throw-error
use utils/misc.nu resolve-git-url

def update-entry [
    entry: record
    --registry: string
    --pkg-version: string
    --branch: string
    --autoload
    --no-autoload
]: nothing -> nothing {
    let target_autoload = if $autoload {
        true
    } else if $no_autoload {
        false
    } else {
        $entry.autoload? | default false
    }

    match $entry.source {
        "git" => {
            let target_branch = ($branch | default $entry.branch)
            let pkg_dir = git-clone $entry.url --branch=$target_branch --directory=(tmp-dir git-clone --ensure)
            let installed_pkg = install-path $pkg_dir --force
            record-installed $installed_pkg --source git --url $entry.url --branch $target_branch --autoload=$target_autoload
            sync-autoload

            if $installed_pkg.version != $entry.version {
                print $"Updated ($entry.name): ($entry.version) -> ($installed_pkg.version)"
            } else {
                print $"Updated ($entry.name) \(($installed_pkg.version)\)"
            }
        },
        "path" => {
            if $entry.path == null or not ($entry.path | path exists) {
                throw-error "package_dir_does_not_exist" (
                    $"Package directory ($entry.path) for '($entry.name)' does not exist"
                )
            }
            let installed_pkg = install-path $entry.path --force
            record-installed $installed_pkg --source path --path $entry.path --autoload=$target_autoload
            sync-autoload

            if $installed_pkg.version != $entry.version {
                print $"Updated ($entry.name): ($entry.version) -> ($installed_pkg.version)"
            } else {
                print $"Updated ($entry.name) \(($installed_pkg.version)\)"
            }
        },
        "registry" => {
            let target_reg = ($registry | default $entry.registry)
            let fetched = fetch-package $entry.name --registry $target_reg --version $pkg_version --refresh

            if $pkg_version == null and $fetched.version == $entry.version {
                if $target_autoload != ($entry.autoload? | default false) {
                    record-installed $entry --source registry --registry $target_reg --autoload=$target_autoload
                    sync-autoload
                }
                print $"Package ($entry.name) is already up to date \(($entry.version)\)"
                return
            }

            let installed_pkg = install-path $fetched.path --force
            record-installed $installed_pkg --source registry --registry $target_reg --autoload=$target_autoload
            sync-autoload
            print $"Updated ($entry.name): ($entry.version) -> ($installed_pkg.version)"
        },
        _ => {
            throw-error "invalid_installed_entry" (
                $"Unknown package source '($entry.source)' for package '($entry.name)'"
            )
        },
    }
}

# Update installed nupm packages
#
# Updates a specific installed package, a git repository / GitHub shorthand,
# or all tracked installed packages when no package name is given.
@example "Update all installed packages" { nupm update }
@example "Update a specific installed package" { nupm update my-package }
@example "Update a package directly from GitHub shorthand" { nupm update nushell/foo }
export def main [
    package?: string@complete-installed     # Package name or git repo to update (default: all installed)
    --registry: string@complete-registries  # Override registry for registry packages
    --pkg-version(-v): string               # Specific version to update to (registry packages)
    --branch: string                        # Override branch or tag name (git packages)
    --autoload                              # Enable autoload.nu loading for updated package(s)
    --no-autoload                           # Disable autoload.nu loading for updated package(s)
    --no-confirm                            # Bypass interactive confirmation
]: nothing -> nothing {
    if not (nupm-home-prompt --no-confirm=$no_confirm) {
        return
    }

    let installed = open-installed

    if $package == null {
        let collections = open-collections
        if ($installed | is-empty) and ($collections | is-empty) {
            print "No installed packages to update."
            return
        }

        let pkg_failures = (
            $installed
            | values
            | sort-by name
            | each {|entry|
                try {
                    update-entry $entry --registry $registry --pkg-version $pkg_version --branch $branch --autoload=$autoload --no-autoload=$no_autoload
                    null
                } catch {|err|
                    print $"Failed to update ($entry.name): ($err.msg)"
                    $entry.name
                }
            }
            | compact
        )

        let col_failures = if ($collections | is-empty) {
            []
        } else {
            try {
                update-all-collections
                []
            } catch {|err|
                print $"Failed to update collections: ($err.msg)"
                ["collections"]
            }
        }

        let failures = ($pkg_failures | append $col_failures)
        if not ($failures | is-empty) {
            throw-error "update_failed" (
                $"Failed to update package\(s\): ($failures | str join ', ')"
            )
        }
        return
    }

    if $package in $installed {
        update-entry ($installed | get $package) --registry $registry --pkg-version $pkg_version --branch $branch --autoload=$autoload --no-autoload=$no_autoload
        return
    }

    let resolved_git_url = resolve-git-url $package
    if $resolved_git_url != null {
        let matches = ($installed | values | where {|e| $e.source == "git" and $e.url == $resolved_git_url })
        if not ($matches | is-empty) {
            update-entry ($matches | first) --branch $branch --autoload=$autoload --no-autoload=$no_autoload
        } else {
            let pkg_dir = git-clone $resolved_git_url --branch=$branch --directory=(tmp-dir git-clone --ensure)
            let installed_pkg = install-path $pkg_dir --force
            record-installed $installed_pkg --source git --url $resolved_git_url --branch $branch --autoload=$autoload
            sync-autoload
            print $"Updated ($installed_pkg.name) \(($installed_pkg.version)\)"
        }
    } else {
        throw-error "package_not_installed" (
            $"Package '($package)' is not installed. Use 'nupm install ($package)' to install it first."
        )
    }
}
