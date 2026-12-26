use std/assert

use ../nupm/utils/dirs.nu
use ../nupm/utils/dirs.nu [ tmp-dir REGISTRY_FILENAME ]
use ../nupm/utils/misc.nu resolve-git-url
use ../nupm

const DIRNAME = path self .
const TEST_REGISTRY_PATH = ([tests packages registry $REGISTRY_FILENAME] | path join)


def with-test-env [closure: closure]: nothing -> nothing {
    let home = tmp-dir nupm_test --ensure
    let cache = tmp-dir 'nupm_test/cache' --ensure
    let temp = tmp-dir 'nupm_test/temp' --ensure
    let reg = { test: $TEST_REGISTRY_PATH }

    with-env {
        NUPM_HOME: $home
        NUPM_CACHE: $cache
        NUPM_TEMP: $temp
        NUPM_REGISTRIES: $reg
    } $closure

    rm --recursive $temp
    rm --recursive $cache
    rm --recursive $home
}

# Examples:
#     make sure `$env.NUPM_HOME/scripts/script.nu` exists
#     > assert installed [scripts script.nu]
def "assert installed" [path_tokens: list<string>] {
    assert ($path_tokens | prepend $env.NUPM_HOME | path join | path exists)
}

def check-file-content [content: string] {
    let file_str = open ($env.NUPM_HOME | path join scripts spam_script.nu)
    assert ($file_str | str contains $content)
}


export def install-script [] {
    with-test-env {
        nupm install --path tests/packages/spam_script

        assert installed [scripts spam_script.nu]
        assert installed [scripts spam_bar.nu]
    }
}

export def install-module [] {
    with-test-env {
        nupm install --path tests/packages/spam_module

        assert installed [scripts script.nu]
        assert installed [modules spam_module]
        assert installed [modules spam_module mod.nu]
    }
}

export def install-custom [] {
    with-test-env {
        nupm install --path tests/packages/spam_custom

        assert installed [plugins nu_plugin_test]
    }
}


export def install-custom-git [] {
    with-test-env {
        nupm install --git https://github.com/nushell/nupm.git

        assert installed [modules nupm]
    }
}

export def resolve-git-url-detection [] {
    # GitHub owner/repo shorthand
    assert equal (resolve-git-url "nushell/foo") "https://github.com/nushell/foo.git"
    assert equal (resolve-git-url "nushell/foo.git") "https://github.com/nushell/foo.git"
    assert equal (resolve-git-url "my-org/my_pkg.nu") "https://github.com/my-org/my_pkg.nu.git"

    # Full URLs
    assert equal (resolve-git-url "https://github.com/nushell/nupm") "https://github.com/nushell/nupm"
    assert equal (resolve-git-url "https://github.com/nushell/nupm.git") "https://github.com/nushell/nupm.git"
    assert equal (resolve-git-url "http://example.com/repo.git") "http://example.com/repo.git"
    assert equal (resolve-git-url "ssh://git@github.com/nushell/nupm.git") "ssh://git@github.com/nushell/nupm.git"
    assert equal (resolve-git-url "git://github.com/nushell/nupm.git") "git://github.com/nushell/nupm.git"
    assert equal (resolve-git-url "git@github.com:nushell/nupm.git") "git@github.com:nushell/nupm.git"

    # Non-git inputs
    assert equal (resolve-git-url "spam_script") null
    assert equal (resolve-git-url "invalid-package") null
    assert equal (resolve-git-url "./local/path") null
    assert equal (resolve-git-url "../parent/path") null
    assert equal (resolve-git-url "/abs/path") null
    assert equal (resolve-git-url "tests/packages/spam_script") null
    assert equal (resolve-git-url "owner/.") null
    assert equal (resolve-git-url "owner/..") null
    assert equal (resolve-git-url 'C:\Users\foo') null
}

export def install-git-shorthand [] {
    with-test-env {
        nupm install nushell/nupm

        assert installed [modules nupm]
    }
}

export def install-git-url-auto [] {
    with-test-env {
        nupm install https://github.com/nushell/nupm.git

        assert installed [modules nupm]
    }
}

export def update-registry-package [] {
    with-test-env {
        nupm install spam_script -v 0.1.0
        check-file-content 0.1.0

        nupm update spam_script
        check-file-content 0.2.0

        let installed = open ($env.NUPM_HOME | path join installed.nuon)
        assert equal $installed.spam_script.version "0.2.0"

        # Running update again when already up to date should succeed
        nupm update spam_script
        check-file-content 0.2.0
    }
}

export def update-path-package [] {
    with-test-env {
        let pkg_copy = ($env.NUPM_TEMP | path join spam_script_local)
        cp --recursive tests/packages/spam_script_old $pkg_copy

        nupm install --path $pkg_copy
        check-file-content 0.1.0

        rm --recursive $pkg_copy
        cp --recursive tests/packages/spam_script $pkg_copy

        nupm update spam_script
        check-file-content 0.2.0

        let installed = open ($env.NUPM_HOME | path join installed.nuon)
        assert equal $installed.spam_script.version "0.2.0"
    }
}

export def update-git-package [] {
    with-test-env {
        nupm install nushell/nupm
        assert installed [modules nupm]

        nupm update nupm
        assert installed [modules nupm]
    }
}

export def update-all-packages [] {
    with-test-env {
        nupm install spam_script -v 0.1.0
        nupm install --path tests/packages/spam_module

        nupm update
        check-file-content 0.2.0
        assert installed [modules spam_module mod.nu]
    }
}

export def update-uninstalled-package-fails [] {
    with-test-env {
        let out = try {
            nupm update nonexistent-pkg
            "wrong value that shouldn't match the assert below"
        } catch {|err|
            $err.msg
        }

        assert ("is not installed" in $out)
    }
}

export def init-print [] {
    with-test-env {
        let custom_home = ($env.NUPM_TEMP | path join init_print_home)
        let out = (nupm init --print --home $custom_home)

        assert ("$env.NUPM_HOME" in $out)
        assert ("NU_LIB_DIRS" in $out)
        assert ("PATH" in $out)
        assert ("use $_nupm_module" in $out)
        assert (not ($custom_home | path exists))
    }
}

export def init-setup [] {
    with-test-env {
        let custom_home = ($env.NUPM_TEMP | path join init_home)
        let autoload = ($env.NUPM_TEMP | path join autoload nupm.nu)

        nupm init --home $custom_home --output $autoload --no-confirm

        assert (($custom_home | path join modules nupm mod.nu) | path exists)
        assert (($custom_home | path join scripts) | path exists)
        assert (($custom_home | path join cache) | path exists)
        assert (($custom_home | path join registry_index.nuon) | path exists)
        assert ($autoload | path exists)

        let res = (^$nu.current-exe --no-config-file --commands $"source ($autoload | to nuon); help nupm" | complete)
        assert equal $res.exit_code 0

        # Idempotent re-run without --force
        nupm init --home $custom_home --output $autoload --no-confirm
        assert ($autoload | path exists)

        # Force overwrite re-run
        nupm init --home $custom_home --output $autoload --force --no-confirm
        assert ($autoload | path exists)
        assert (($custom_home | path join autoload.nu) | path exists)
    }
}

def create-mock-collection-repo [dir: path]: nothing -> path {
    mkdir (
        $dir | path join aliases git
    ) (
        $dir | path join custom-completions cargo
    ) (
        $dir | path join custom-completions git
    ) (
        $dir | path join modules sample_mod
    ) (
        $dir | path join themes nu-themes
    )

    'export alias mock-gs = echo "git status v1"'
    | save --raw ($dir | path join aliases git git-aliases.nu)

    'export extern "mock-cargo" []'
    | save --raw ($dir | path join custom-completions cargo cargo-completions.nu)

    'export extern "mock-git" []'
    | save --raw ($dir | path join custom-completions git git-completions.nu)

    'export def hello [] { "hello from sample_mod" }'
    | save --raw ($dir | path join modules sample_mod mod.nu)

    '{ name: "nu-themes", version: "0.1.0", type: "module" }'
    | save --raw ($dir | path join themes nupm.nuon)

    'export def theme [] { "mock theme" }'
    | save --raw ($dir | path join themes nu-themes mod.nu)

    git -C $dir init | ignore
    git -C $dir config user.email "test@example.com" | ignore
    git -C $dir config user.name "Test" | ignore
    git -C $dir add . | ignore
    git -C $dir commit -m "init" | ignore

    $dir
}

export def collection-add-and-list [] {
    with-test-env {
        let repo = (create-mock-collection-repo ($env.NUPM_TEMP | path join mock_nu_scripts))

        nupm collection add $repo --name nu_scripts --no-confirm

        let cols = (nupm collection list)
        assert equal ($cols | length) 1
        assert equal $cols.0.name "nu_scripts"
        assert equal $cols.0.enabled_count 0

        let items = (nupm collection list nu_scripts)
        assert ("aliases/git" in ($items | get item))
        assert ("custom-completions/cargo" in ($items | get item))
        assert ("custom-completions/git" in ($items | get item))
        assert ("modules/sample_mod" in ($items | get item))
        assert ("themes" in ($items | get item))

        let completions = (nupm collection list nu_scripts --category custom-completions)
        assert equal ($completions | length) 2
    }
}

export def collection-enable-autoload-and-verify [] {
    with-test-env {
        let repo = (create-mock-collection-repo ($env.NUPM_TEMP | path join mock_nu_scripts))
        nupm collection add $repo --name nu_scripts --no-confirm

        nupm collection enable nu_scripts aliases/git custom-completions/cargo modules/sample_mod themes

        let autoload = ($env.NUPM_HOME | path join autoload.nu)
        assert ($autoload | path exists)
        let autoload_content = (open --raw $autoload)
        assert ("git-aliases.nu" in $autoload_content)
        assert ("cargo-completions.nu" in $autoload_content)
        assert (not ("sample_mod" in $autoload_content))

        let alias_res = (^$nu.current-exe --no-config-file --commands $"source ($autoload | to nuon); mock-gs" | complete)
        assert equal $alias_res.exit_code 0
        assert equal ($alias_res.stdout | str trim) "git status v1"

        let ext_res = (^$nu.current-exe --no-config-file --commands $"source ($autoload | to nuon); scope commands | where name == 'mock-cargo' | length" | complete)
        assert equal $ext_res.exit_code 0
        assert equal ($ext_res.stdout | str trim) "1"

        assert installed [modules sample_mod mod.nu]
        assert installed [modules nu-themes mod.nu]
    }
}

export def collection-enable-no-autoload [] {
    with-test-env {
        let repo = (create-mock-collection-repo ($env.NUPM_TEMP | path join mock_nu_scripts))
        nupm collection add $repo --name nu_scripts --no-confirm

        nupm collection enable nu_scripts custom-completions/cargo --no-autoload

        let autoload_content = (open --raw ($env.NUPM_HOME | path join autoload.nu))
        assert (not ("cargo-completions.nu" in $autoload_content))
    }
}

export def collection-ambiguous-name-fails [] {
    with-test-env {
        let repo = (create-mock-collection-repo ($env.NUPM_TEMP | path join mock_nu_scripts))
        nupm collection add $repo --name nu_scripts --no-confirm

        let out = try {
            nupm collection enable nu_scripts git
            "should not reach here"
        } catch {|err|
            $err.msg
        }

        assert ("ambiguous" in ($out | str lowercase))
        assert ("aliases/git" in $out)
        assert ("custom-completions/git" in $out)
    }
}

export def collection-disable-and-remove [] {
    with-test-env {
        let repo = (create-mock-collection-repo ($env.NUPM_TEMP | path join mock_nu_scripts))
        nupm collection add $repo --name nu_scripts --no-confirm
        nupm collection enable nu_scripts aliases/git modules/sample_mod themes

        nupm collection disable nu_scripts aliases/git
        let autoload_content = (open --raw ($env.NUPM_HOME | path join autoload.nu))
        assert (not ("git-aliases.nu" in $autoload_content))

        nupm collection remove nu_scripts
        assert equal (nupm collection list | length) 0
        assert (not (($env.NUPM_HOME | path join modules sample_mod) | path exists))
        assert (not (($env.NUPM_HOME | path join modules nu-themes) | path exists))
        assert (not (($env.NUPM_HOME | path join collections nu_scripts) | path exists))
    }
}

export def collection-update [] {
    with-test-env {
        let repo = (create-mock-collection-repo ($env.NUPM_TEMP | path join mock_nu_scripts))
        nupm collection add $repo --name nu_scripts --no-confirm
        nupm collection enable nu_scripts aliases/git

        'export alias mock-gs = echo "git status v2"'
        | save --raw --force ($repo | path join aliases git git-aliases.nu)
        git -C $repo add . | ignore
        git -C $repo commit -m "update alias" | ignore

        nupm collection update nu_scripts

        let autoload = ($env.NUPM_HOME | path join autoload.nu)
        let alias_res = (^$nu.current-exe --no-config-file --commands $"source ($autoload | to nuon); mock-gs" | complete)
        assert equal $alias_res.exit_code 0
        assert equal ($alias_res.stdout | str trim) "git status v2"
    }
}

export def collection-edit-path-and-override [] {
    with-test-env {
        let repo = (create-mock-collection-repo ($env.NUPM_TEMP | path join mock_nu_scripts))
        nupm collection add $repo --name nu_scripts --no-confirm
        nupm collection enable nu_scripts aliases/git

        let target = (nupm collection edit nu_scripts aliases/git --path)
        assert ($target | path exists)
        assert ("overrides" in $target)

        'export alias mock-gs = echo "git status custom"'
        | save --raw --force $target

        let listed = (nupm collection list nu_scripts --enabled | where item == "aliases/git" | first)
        assert equal $listed.override true

        let autoload = ($env.NUPM_HOME | path join autoload.nu)
        let alias_res = (^$nu.current-exe --no-config-file --commands $"source ($autoload | to nuon); mock-gs" | complete)
        assert equal $alias_res.exit_code 0
        assert equal ($alias_res.stdout | str trim) "git status custom"
    }
}

export def collection-edit-preserved-on-update [] {
    with-test-env {
        let repo = (create-mock-collection-repo ($env.NUPM_TEMP | path join mock_nu_scripts))
        nupm collection add $repo --name nu_scripts --no-confirm
        nupm collection enable nu_scripts aliases/git

        let target = (nupm collection edit nu_scripts aliases/git --path)
        'export alias mock-gs = echo "git status custom"'
        | save --raw --force $target

        'export alias mock-gs = echo "git status v2"'
        | save --raw --force ($repo | path join aliases git git-aliases.nu)
        git -C $repo add . | ignore
        git -C $repo commit -m "upstream update" | ignore

        nupm collection update nu_scripts

        let autoload = ($env.NUPM_HOME | path join autoload.nu)
        let alias_res = (^$nu.current-exe --no-config-file --commands $"source ($autoload | to nuon); mock-gs" | complete)
        assert equal $alias_res.exit_code 0
        assert equal ($alias_res.stdout | str trim) "git status custom"
    }
}

export def collection-edit-diff-and-reset [] {
    with-test-env {
        let repo = (create-mock-collection-repo ($env.NUPM_TEMP | path join mock_nu_scripts))
        nupm collection add $repo --name nu_scripts --no-confirm
        nupm collection enable nu_scripts aliases/git

        let target = (nupm collection edit nu_scripts aliases/git --path)
        'export alias mock-gs = echo "git status custom"'
        | save --raw --force $target

        'export alias mock-gs = echo "git status v2"'
        | save --raw --force ($repo | path join aliases git git-aliases.nu)
        git -C $repo add . | ignore
        git -C $repo commit -m "upstream update" | ignore

        nupm collection update nu_scripts

        let diff_out = (nupm collection edit nu_scripts aliases/git --diff)
        assert ("git status v2" in $diff_out)
        assert ("git status custom" in $diff_out)

        nupm collection edit nu_scripts aliases/git --reset
        assert (not ($target | path exists))

        let listed = (nupm collection list nu_scripts --enabled | where item == "aliases/git" | first)
        assert equal $listed.override false

        let autoload = ($env.NUPM_HOME | path join autoload.nu)
        let alias_res = (^$nu.current-exe --no-config-file --commands $"source ($autoload | to nuon); mock-gs" | complete)
        assert equal $alias_res.exit_code 0
        assert equal ($alias_res.stdout | str trim) "git status v2"
    }
}

export def list-and-uninstall [] {
    with-test-env {
        nupm install --path tests/packages/spam_script
        nupm install --path tests/packages/spam_module

        let items = (nupm list)
        assert equal ($items | length) 2
        assert ("spam_script" in ($items | get name))
        assert ("spam_module" in ($items | get name))

        nupm uninstall spam_script
        assert (not (($env.NUPM_HOME | path join scripts spam_script.nu) | path exists))
        assert (not (($env.NUPM_HOME | path join scripts spam_bar.nu) | path exists))

        nupm uninstall spam_module
        assert (not (($env.NUPM_HOME | path join modules spam_module) | path exists))
        assert equal (nupm list | length) 0
    }
}

export def install-autoload-script-and-module [] {
    with-test-env {
        nupm install --path tests/packages/spam_script --autoload
        nupm install --path tests/packages/spam_module --autoload

        let items = (nupm list)
        assert equal ($items | where name == "spam_script" | first | get autoload) true
        assert equal ($items | where name == "spam_module" | first | get autoload) true

        let autoload = ($env.NUPM_HOME | path join autoload.nu)
        let content = (open --raw $autoload)
        assert ($content | str contains "source ")
        assert ($content | str contains "spam_script.nu")
        assert ($content | str contains "use ")
        assert ($content | str contains "spam_module")

        # Update preserves autoload flag by default
        nupm update spam_script
        assert equal (nupm list | where name == "spam_script" | first | get autoload) true

        # --no-autoload removes it from autoload.nu
        nupm update spam_script --no-autoload
        assert equal (nupm list | where name == "spam_script" | first | get autoload) false
        assert (not ((open --raw $autoload) | str contains "spam_script.nu"))

        # Uninstall removes module from autoload.nu
        nupm uninstall spam_module
        assert (not ((open --raw $autoload) | str contains "spam_module"))
    }
}

export def install-from-local-registry [] {
    with-test-env {
        $env.NUPM_REGISTRIES = {}
        nupm install --registry $TEST_REGISTRY_PATH spam_script
        check-file-content 0.2.0
    }

    with-test-env {
        nupm install --registry test spam_script
        check-file-content 0.2.0
    }

    with-test-env {
        nupm install spam_script
        check-file-content 0.2.0
    }

    with-test-env {
        $env.NUPM_GIT_CLONE_ARGS = [
            "--reference-if-able"
            ($DIRNAME | path join ".." | path expand)
            "--revision"
            (git rev-parse HEAD)
        ]

        nupm install spam_git
    }
}

export def install-with-version [] {
    with-test-env {
        nupm install spam_script -v 0.1.0
        check-file-content 0.1.0
    }
}

export def install-multiple-registries-fail [] {
    with-test-env {
        $env.NUPM_REGISTRIES.test2 = $TEST_REGISTRY_PATH

        let out = try {
            nupm install spam_script
            "wrong value that shouldn't match the assert below"
        } catch {|err|
            $err.msg
        }

        assert ("Multiple registries contain package spam_script" in $out)
    }
}

export def install-package-not-found [] {
    with-test-env {
        let out = try {
            nupm install invalid-package
            "wrong value that shouldn't match the assert below"
        } catch {|err|
            $err.msg
        }

        assert ("Package invalid-package not found in any registry" in $out)
    }
}

export def search-registry [] {
    with-test-env {
        assert ((nupm search spam | length) == 5)
    }
}

export def nupm-status-module [] {
    with-test-env {
        let files = (nupm status tests/packages/spam_module).files
        assert ($files.0 ends-with (
            [tests packages spam_module spam_module mod.nu] | path join))
        assert ($files.1.0 ends-with (
            [tests packages spam_module script.nu] | path join))
    }
}

export def env-vars-are-set [] {
    (hide-env --ignore-errors
        NUPM_HOME
        NUPM_TEMP
        NUPM_CACHE
        NUPM_REGISTRIES)

    use ../nupm

    assert equal $env.NUPM_HOME $dirs.DEFAULT_NUPM_HOME
    assert equal $env.NUPM_TEMP $dirs.DEFAULT_NUPM_TEMP
    assert equal $env.NUPM_CACHE $dirs.DEFAULT_NUPM_CACHE
    (assert equal
        $env.NUPM_REGISTRIES
        ($env.NUPM_REGISTRIES | merge $dirs.DEFAULT_NUPM_REGISTRIES))
}

export def generate-local-registry [] {
    with-test-env {
        mkdir ($env.NUPM_TEMP | path join packages registry)

        let reg_file = $TEST_REGISTRY_PATH
        let tmp_reg_file = [
            $env.NUPM_TEMP packages registry test_registry.nuon
        ]
        | path join

        touch $tmp_reg_file

        [spam_script spam_script_old spam_custom spam_module] | each {|pkg|
            cd ([tests packages $pkg] | path join)
            nupm publish $tmp_reg_file --local --save --path (".." | path join $pkg)
        }

        do {
            let pkg = "spam_git"
            cd ([tests packages $pkg] | path join)
            nupm publish $tmp_reg_file --git --save --info {url: "https://github.com/nushell/nupm.git" revision: "main"} --path $"tests/packages/($pkg)"
        }

        let actual = open $tmp_reg_file | to nuon
        let expected = open $reg_file | to nuon

        assert equal $actual $expected
    }
}

export def registry-list [] {
    with-test-env {
        # Get list of registries
        let registries = nupm registry list

        # Should have test registry from test environment
        assert equal ($registries | length) 1
        assert equal $registries.0.name "test"
        assert equal $registries.0.url $TEST_REGISTRY_PATH
    }
}

export def registry-add [] {
    with-test-env {
        # Add a new registry
        nupm registry add test-registry https://example.com/test.nuon

        # Verify registry was added
        let registries = nupm registry list
        assert equal ($registries | length) 2

        let test_reg = $registries | where name == "test-registry" | first
        assert equal $test_reg.name "test-registry"
        assert equal $test_reg.url "https://example.com/test.nuon"

        # Try to add duplicate registry (should fail)
        let add_result = try {
            nupm registry add test-registry https://duplicate.com/test.nuon
            "should not reach here"
        } catch {|err|
            $err.msg
        }

        assert ("Registry 'test-registry' already exists" in $add_result)

        # Add another registry
        nupm registry add another-registry ./local-registry.nuon

        let registries_final = nupm registry list
        assert equal ($registries_final | length) 3

        let another_reg = $registries_final | where name == "another-registry" | first
        assert equal $another_reg.name "another-registry"
        assert equal $another_reg.url "./local-registry.nuon"
    }
}

export def registry-set-url [] {
    with-test-env {
        # Add a registry first
        nupm registry add test-registry https://example.com/test.nuon

        # Update the registry URL
        nupm registry set-url test-registry https://updated-example.com/registry.nuon

        # Verify URL was updated
        let registries = nupm registry list
        let test_reg = $registries | where name == "test-registry" | first
        assert equal $test_reg.url "https://updated-example.com/registry.nuon"

        # Update again to different URL
        nupm registry set-url test-registry ./local-path.nuon

        let registries_updated = nupm registry list
        let test_reg_updated = $registries_updated | where name == "test-registry" | first
        assert equal $test_reg_updated.url "./local-path.nuon"
    }
}

export def registry-remove [] {
    with-test-env {
        # Add registries first
        nupm registry add test-registry https://example.com/test.nuon
        nupm registry add another-registry https://another.com/registry.nuon

        # Verify both were added
        let registries_before = nupm registry list
        assert equal ($registries_before | length) 3  # 1 default + 2 added

        # Remove one registry
        nupm registry remove test-registry

        # Verify registry was removed
        let registries_after = nupm registry list
        assert equal ($registries_after | length) 2
        assert equal ($registries_after | where name == "test-registry" | length) 0
        assert equal ($registries_after | where name == "another-registry" | length) 1

        # Remove the other registry
        nupm registry remove another-registry

        let registries_final = nupm registry list
        assert equal ($registries_final | length) 1  # Only default registry left
    }
}

export def registry-rename [] {
    with-test-env {
        # Add a registry first
        nupm registry add test-registry https://example.com/test.nuon

        # Rename the registry
        nupm registry rename test-registry renamed-registry

        # Verify registry was renamed
        let registries = nupm registry list
        assert equal ($registries | where name == "test-registry" | length) 0
        assert equal ($registries | where name == "renamed-registry" | length) 1

        let renamed_reg = $registries | where name == "renamed-registry" | first
        assert equal $renamed_reg.url "https://example.com/test.nuon"

        # Rename again
        nupm registry rename renamed-registry final-name

        let registries_final = nupm registry list
        let final_reg = $registries_final | where name == "final-name" | first
        assert equal $final_reg.url "https://example.com/test.nuon"
        assert equal ($registries_final | where name == "renamed-registry" | length) 0
    }
}

export def registry-describe [] {
    with-test-env {
        # Describe the test registry that's already configured
        let description = nupm registry describe test

        # Verify we get package information
        assert (($description | length) > 0)

        # Check for expected packages from the test registry
        let spam_scripts = $description | where name == "spam_script"
        assert (($spam_scripts | length) > 0)

        # Check that we have the latest version
        let spam_script_latest = $spam_scripts | where version == "0.2.0"
        if (($spam_script_latest | length) > 0) {
            let pkg = $spam_script_latest | first
            assert equal $pkg.name "spam_script"
            assert equal $pkg.source "local"
            assert equal $pkg.version "0.2.0"
        }

        # Test error case with non-existent registry
        let describe_result = try {
            nupm registry describe non-existent-registry
            "should not reach here"
        } catch {|err|
            $err.msg
        }

        assert ("Registry 'non-existent-registry' not found" in $describe_result)
    }
}
