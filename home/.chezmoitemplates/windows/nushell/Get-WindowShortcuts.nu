use ./leopardwm.nu leopard-rows

# Parse the deployed configs as data. Never evaluate a command from a binding.
def chord [keys: string, modifier: string] {
    let names = {
        mod: $modifier, super: Win, slash: "/", oem_question: "/",
        bracketleft: "[", bracketright: "]", comma: ",", period: ".",
        minus: "-", equal: "=", grave: "`", page_down: PageDown, page_up: PageUp,
        print: PrintScreen
    }
    $keys | split row "+" | each {|key|
        $names | get --optional ($key | str lowercase) | default ($key | str capitalize)
    } | str join "+"
}

def action [command: string] {
    if ($command | str contains 'Show-WindowShortcuts.ps1') {
        "快捷键面板"
    } else {
        $command | str replace --all --regex '[\t\r\n]+' ' '
    }
}

def glaze-rows [config: path] {
    let cfg = open --raw $config | from yaml
    let modes = [{name: "默认", keybindings: $cfg.keybindings}] | append ($cfg.binding_modes? | default [])
    $modes | each {|mode|
        $mode.keybindings | each {|entry|
            let commands = $entry.commands | each {|cmd| action $cmd } | str join ' → '
            $entry.bindings | each {|key| [(chord $key Alt) $commands $mode.name] }
        } | flatten
    } | flatten
}

# Resolve include paths relative to the file containing the directive.
def wiri-nodes [file: path, parents: list<string> = []] {
    let path = $file | path expand
    if $path in $parents { error make {msg: $"Circular Wiri include: ($path)"} }
    open --raw $path | from kdl --spec 1 | each {|node|
        if $node.name != 'include' { return [$node] }
        let child = $path | path dirname | path join $node.args.0
        if ($node.props.optional? | default false) and not ($child | path exists) { return [] }
        wiri-nodes $child ($parents | append $path)
    } | flatten
}

def wiri-action [node: record] {
    let options = $node.props | items {|key, value| $"($key)=($value)" }
    action ([$node.name] | append $node.args | append $options | str join ' ')
}

def wiri-rows [config: path] {
    let nodes = wiri-nodes $config
    let mod = $nodes | where name == input | get children | flatten
        | where name == mod-key | get -o 0.args.0 | default alt | str capitalize
    let modifier = if $mod == 'Super' { 'Win' } else { $mod }
    let main = $nodes | where name == binds | get children | flatten
    let recent = $nodes | where name == recent-windows | get children | flatten
        | where name == binds | get children | flatten
    [$main $recent] | enumerate | each {|group|
        let mode = if $group.index == 0 { "默认" } else { "最近窗口" }
        $group.item | each {|entry|
            let commands = $entry.children | each {|node| wiri-action $node } | str join ' → '
            [(chord $entry.name $modifier) $commands $mode]
        }
    } | flatten
}

def main [manager: string, config: path, output: path, defaults?: path] {
    let rows = match $manager {
        GlazeWM => { glaze-rows $config }
        Wiri => { wiri-rows $config }
        LeopardWM => { leopard-rows $config $defaults }
    }
    let lines = $rows | each {|row|
        let line = $row | str join (char tab)
        if ($row.0 | str trim | is-empty) or ($row.1 | str trim | is-empty) or $line !~ '^[^\t\r\n\x00]+\t[^\t\r\n\x00]+\t[^\t\r\n\x00]*$' {
            error make {msg: "Invalid shortcut fields"}
        }
        $line
    }
    let context = if $manager == 'LeopardWM' { "浮动 WezTerm" } else { "模式" }
    let guide = [$"($manager)(char tab)($context)" ...$lines] | str join (char nl)
    if ($lines | is-empty) or ($lines | length) > 2000 or ($guide | str length --utf-8-bytes) > 262144 {
        error make {msg: "Expected 1 to 2000 shortcuts and at most 256 KiB for CapsLayer"}
    }
    # Save UTF-8 directly, independent of the calling console's code page.
    $guide | save --raw $output
}
