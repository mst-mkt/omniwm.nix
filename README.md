# omniwm.nix

Nix flake for [OmniWM](https://github.com/OmniNull/OmniWM), a macOS tiling window manager. It provides the package, a Home Manager module, and helpers for writing its settings.

## Why this flake

Home Manager ships its own [`programs.omniwm`](https://github.com/nix-community/home-manager/blob/master/modules/programs/omniwm.nix), which installs `pkgs.omniwm`, starts the launchd agent, and writes `settings` as given. This flake's module uses the same option path and replaces the built-in one when imported. The difference is in how `settings` is handled.

|                         | Home Manager built-in                                                                                                              | This flake                                                                                                                                                                                                                        |
| ----------------------- | ---------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `settings`              | Written as given. OmniWM rejects a `settings.toml` that is missing a required key, so the value has to spell out the whole schema. | Merged into [the default `settings.toml`](./settings-defaults.toml) of the packaged OmniWM version, so you write only what you change. The defaults are regenerated with every version bump, so new keys arrive with the package. |
| `hotkeys`               | Written as given.                                                                                                                  | Merged per `id`. Unknown ids fail at evaluation, as OmniWM would otherwise reject the whole file at login.                                                                                                                        |
| Runtime changes         | Not saved while `settings` is declared, as OmniWM cannot write to the Nix store.                                                   | Saved, and kept across switches for the paths listed in `preserveSettings`.                                                                                                                                                       |
| `settings.toml` on disk | Symlink into the Nix store.                                                                                                        | Writable copy, as OmniWM rewrites the file at startup. The previous file is kept as `settings.toml.bak`.                                                                                                                          |
| Helpers                 | None.                                                                                                                              | `lib` for the parts that are tedious to write by hand, such as ids and colors.                                                                                                                                                    |

## Usage

```nix
{
  inputs.omniwm = {
    url = "github:mst-mkt/omniwm.nix";
    inputs.nixpkgs.follows = "nixpkgs";
  };
}
```

```nix
{ inputs, ... }:
let
  omniwmLib = inputs.omniwm.lib;
in
{
  imports = [ inputs.omniwm.homeManagerModules.default ];

  programs.omniwm = {
    enable = true;
    preserveSettings = [
      "monitors"
      "routing"
    ];
    settings = {
      general.defaultLayoutType = "dwindle";
      gaps.size = 12.0;
      borders.color = omniwmLib.colors.fromHex "#7aa2f7";

      workspaces = omniwmLib.workspaces [
        { displayName = "browse"; }
        { displayName = "code"; }
        { displayName = "chat"; monitorAssignment.type = "secondary"; }
      ];

      appRules = [
        (omniwmLib.appRule "com.apple.finder" { layout = "float"; })
        (omniwmLib.appRule "com.google.Chrome" { assignToWorkspace = "1"; })
      ];

      hotkeys = omniwmLib.hotkeys {
        "focus.left" = "Option+H";
        "focus.down" = "Option+J";
        "focus.up" = "Option+K";
        "focus.right" = "Option+L";
      };
    };
  };
}
```

## Home Manager module

| Option              | Default                       | Description                                                                       |
| ------------------- | ----------------------------- | --------------------------------------------------------------------------------- |
| `enable`            | `false`                       | Install OmniWM and manage its settings.                                           |
| `package`           | this flake's package          | Another package works as long as it accepts this flake's default `settings.toml`. |
| `settings`          | `null`                        | Attribute set or path to a TOML file. `null` leaves the file unmanaged.           |
| `preserveSettings`  | `[ ]`                         | Paths kept from the existing `settings.toml` instead of being regenerated.        |
| `mutableSettings`   | `true`                        | Deploy a writable copy instead of a symlink into the Nix store.                   |
| `launchd.enable`    | `true`                        | Start OmniWM with a launchd agent.                                                |
| `launchd.keepAlive` | `{ SuccessfulExit = false; }` | launchd's `KeepAlive` key for the agent.                                          |

OmniWM rejects a settings file that is missing a required key, so `settings` is merged into [OmniWM's own default `settings.toml`](./settings-defaults.toml). The keys are documented in the [Settings Reference](https://omniwm.app/config/settings-reference/).

- `hotkeys` must list every action exactly once, so its entries are merged per `id` instead of replacing the list. Unknown ids fail at evaluation.
- Other lists (`workspaces`, `appRules`, `monitor*Overrides`) replace the defaults wholesale.
- OmniWM rewrites the file at startup, so by default it is deployed as a writable copy.
- Changes made at runtime (GUI, monitor overrides) are overwritten on the next activation unless the path is listed in `preserveSettings`.
- The file is replaced only when its settings values differ from the generated ones, and the previous file is then kept as `settings.toml.bak`.
- The writable copy is written by the activation entry `omniwmSettings` (only with `mutableSettings`), which other entries can be ordered against.

### Keeping settings that OmniWM owns at runtime

`preserveSettings` takes dot-separated paths into `settings.toml`. Each activation keeps the value the file already holds at those paths, instead of replacing it with the generated one.

Use it for the settings that are easier to make on the machine than to declare, such as the per-display settings and the OmniShell permissions. `lib.monitor.*` and `lib.routingArrangement` can declare the per-display settings too, but each entry needs the display's UUID read off the machine first.

Those settings live under these paths.

```nix
programs.omniwm.preserveSettings = [
  "monitorBarOverrides"
  "monitorDwindleOverrides"
  "monitorGapOverrides"
  "monitorNiriOverrides"
  "monitorOrientationOverrides"
  "monitors"
  "routing"
  "shellPermissions"
];
```

- A listed path must not also be set in `settings`. Both at once fails at evaluation.
- The built-in default is used on the first activation, and whenever the existing file does not hold the path.
- Requires `mutableSettings = true`. OmniWM cannot write to a read-only symlink into the store, so there is nothing to keep.

## Settings helpers

`lib` exposes pure functions for the parts of the settings that are tedious to write by hand.

<table>
  <thead>
    <tr>
      <th>Function</th>
      <th>Description</th>
      <th>Example</th>
      <th>Result</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <td><code>hotkeys</code></td>
      <td>Builds the <code>hotkeys</code> list from <code>id = binding</code> pairs.</td>
      <td><pre lang="nix">hotkeys {
  "focus.left" = "Option+H";
}</pre></td>
      <td><pre lang="nix">[
  {
    id = "focus.left";
    binding = "Option+H";
  }
]</pre></td>
    </tr>
    <tr>
      <td><code>colors.fromHex</code></td>
      <td>Hex string to <code>{ red, green, blue, alpha }</code>. The alpha digits are optional.</td>
      <td><pre lang="nix">colors.fromHex "#33ccff"</pre></td>
      <td><pre lang="nix">{
  red = 0.2;
  green = 0.8;
  blue = 1.0;
  alpha = 1.0;
}</pre></td>
    </tr>
    <tr>
      <td><code>colors.toHex</code></td>
      <td><code>{ red, green, blue, alpha }</code> to a hex string. Alpha digits only when alpha &lt; 1.0.</td>
      <td><pre lang="nix">colors.toHex {
  red = 0.2;
  green = 0.8;
  blue = 1.0;
  alpha = 1.0;
}</pre></td>
      <td><pre lang="nix">"#33ccff"</pre></td>
    </tr>
    <tr>
      <td><code>appRule</code></td>
      <td>App rule with a deterministic <code>id</code>.</td>
      <td><pre lang="nix">appRule "com.apple.finder" {
  layout = "float";
}</pre></td>
      <td><pre lang="nix">{
  id = &lt;uuid&gt;;
  bundleId = "com.apple.finder";
  layout = "float";
}</pre></td>
    </tr>
    <tr>
      <td><code>workspaces</code></td>
      <td>Builds the <code>workspaces</code> list. <code>name</code> is the position in the list; each entry also gets a deterministic <code>id</code>, <code>layoutType = "default"</code>, and the main monitor.</td>
      <td><pre lang="nix">workspaces [
  { }
  { displayName = "chat"; monitorAssignment.type = "secondary"; }
]</pre></td>
      <td><pre lang="nix">[
  {
    id = &lt;uuid&gt;;
    name = "1";
    layoutType = "default";
    monitorAssignment.type = "main";
  }
  {
    id = &lt;uuid&gt;;
    name = "2";
    displayName = "chat";
    layoutType = "default";
    monitorAssignment.type = "secondary";
  }
]</pre></td>
    </tr>
    <tr>
      <td><code>monitor.*</code></td>
      <td>Entry for one per-monitor list, with <code>monitorName</code>. <code>bar</code>, <code>dwindle</code>, <code>gap</code> and <code>niri</code> also get a deterministic <code>id</code>, which <code>orientation</code> and <code>routing</code> do not have.</td>
      <td><pre lang="nix">monitor.gap "DELL U2720Q" {
  monitorDisplayUUID = "37d8832a-2d66-02ca-b9f7-8f30a301b230";
  innerGap = 8.0;
}</pre></td>
      <td><pre lang="nix">{
  id = &lt;uuid&gt;;
  monitorName = "DELL U2720Q";
  monitorDisplayUUID = "37D8832A-2D66-02CA-B9F7-8F30A301B230";
  innerGap = 8.0;
}</pre></td>
    </tr>
    <tr>
      <td><code>routingArrangement</code></td>
      <td>Element of <code>routing.arrangements</code> with a deterministic <code>id</code>. The monitors are built with <code>monitor.routing</code>.</td>
      <td><pre lang="nix">routingArrangement [
  (monitor.routing "DELL U2720Q" {
    monitorDisplayUUID = "37d8832a-2d66-02ca-b9f7-8f30a301b230";
    gridColumn = 0;
    gridRow = 0;
  })
]</pre></td>
      <td><pre lang="nix">{
  id = &lt;uuid&gt;;
  monitors = [
    {
      monitorName = "DELL U2720Q";
      monitorDisplayUUID = "37D8832A-2D66-02CA-B9F7-8F30A301B230";
      gridColumn = 0;
      gridRow = 0;
    }
  ];
}</pre></td>
    </tr>
  </tbody>
</table>

The ids are UUIDs derived from the inputs, so they stay the same across rebuilds.

OmniWM identifies workspaces by number, so `workspaces` takes `name` from the position in the list, and `assignToWorkspace` refers to that number rather than to `displayName`.

Hotkey ids are listed in [settings-defaults.toml](./settings-defaults.toml). Ids that OmniWM builds from a number or a name are missing from that file but accepted as well, such as `switchWorkspace.9` for workspace 10 and `openApp.<bundle id>` to open an app.

Bindings use OmniWM's own notation, such as `"Option+Shift+Left Arrow"`; OmniWM rejects the whole file when it cannot parse one.

## Binary cache

Prebuilt packages are available from Cachix. Add the cache with `cachix use` or in the Nix settings.

```sh
cachix use mst-mkt
```

```nix
nix.settings = {
  extra-substituters = [ "https://mst-mkt.cachix.org" ];
  extra-trusted-public-keys = [ "mst-mkt.cachix.org-1:Ap1WSTd2tPEsFkNutQ7+X8OGtv7kOy9Q+xzvBvcL7FU=" ];
};
```

## Contributing

Feedback from real users is welcome. Please file it as an [issue](https://github.com/mst-mkt/omniwm.nix/issues). When contributing changes, the setup below is available.

### Development

`nix develop ./dev` or `direnv allow` enters the dev shell.

| Command                           | Purpose                                                                                                                                                  |
| --------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `nix run ./dev#format`            | Format.                                                                                                                                                  |
| `nix run ./dev#test`              | Nix and nushell tests.                                                                                                                                   |
| `nix run ./dev#generate-defaults` | Regenerate `settings-defaults.json`. Needs a Mac that meets OmniWM's [build requirements](https://github.com/OmniNull/OmniWM/blob/main/CONTRIBUTING.md). |
| `nix flake check ./dev`           | Format check and tests, as CI runs them.                                                                                                                 |

`settings-defaults.json` is OmniWM's default settings as JSON. [codegen/generate-defaults.nu](./codegen/generate-defaults.nu) generates it from the upstream sources at the packaged tag. The Update workflow bumps the version and regenerates the file daily, so neither needs to be done by hand.

## Acknowledgements

Parts of this flake draw on the following configurations.

- Home Manager's [`programs.omniwm`](https://github.com/nix-community/home-manager/blob/master/modules/programs/omniwm.nix)
- [ryoppippi/dotfiles](https://github.com/ryoppippi/dotfiles/tree/main/nix/modules/darwin/programs/omniwm)
- [ChrisPWill/system-nix](https://github.com/ChrisPWill/system-nix/tree/master/modules/home/desktop/wm/omniwm)

## License

- [MIT](./LICENSE), unless noted below
- GPL-2.0-only for the files derived from the [OmniWM](https://github.com/OmniNull/OmniWM) sources
  - `settings-defaults.toml`
  - `settings-defaults.json`
  - `codegen/GenerateDefaultsTemplateTests.swift`
