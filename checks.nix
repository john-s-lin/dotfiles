{
  self,
  nixpkgs,
  nixosConfigurations,
  darwinConfigurations,
  homeConfigurations,
}:
let
  lib = nixpkgs.lib;

  systems = [
    "aarch64-darwin"
    "x86_64-linux"
    "aarch64-linux"
  ];

  forbiddenPersonalPackages = [
    "gmailctl"
    "opencode"
    "opencode2"
    "pi"
    "pi-coding-agent"
    "antigravity"
    "antigravity-cli"
    "hermes-agent"
    "herdr"
    "herdr-core"
    "rclone"
    "tailscale"
    "mullvad"
    "mullvad-vpn"
    "zen"
    "zen-browser"
    "google-chrome"
    "localsend"
    "zed"
    "zed-editor"
  ];

  pkgName = p: lib.getName p;
  brewName = b: if builtins.isAttrs b then (b.name or "") else toString b;

  findForbidden =
    forbidden: names:
    lib.unique (builtins.filter (n: builtins.elem n forbidden) names);

  # 1. airgap-eval: pure Nix evaluation assertions on work hosts.
  workCfg = darwinConfigurations."gala".config;
  workHmCfg = workCfg.home-manager.users.johnslin;
  nimbusCfg = homeConfigurations."johnslin@nimbus".config;

  workSystemForbidden = findForbidden forbiddenPersonalPackages (
    map pkgName (workCfg.environment.systemPackages or [ ])
  );
  workHomebrewForbidden = findForbidden forbiddenPersonalPackages (
    (map brewName (workCfg.homebrew.casks or [ ]))
    ++ (map brewName (workCfg.homebrew.brews or [ ]))
  );
  workHmForbidden = findForbidden forbiddenPersonalPackages (
    map pkgName (workHmCfg.home.packages or [ ])
  );
  nimbusForbidden = findForbidden (forbiddenPersonalPackages ++ [ "shpool" ]) (
    map pkgName (nimbusCfg.home.packages or [ ])
  );

  airgapEvalFailures = lib.flatten [
    (lib.optional (workCfg.networking.hostName != null)
      "gala: networking.hostName must be null, got ${toString workCfg.networking.hostName}"
    )
    (lib.optional (workCfg.networking.localHostName != null)
      "gala: networking.localHostName must be null, got ${toString workCfg.networking.localHostName}"
    )
    (lib.optional (workCfg.networking.computerName != null)
      "gala: networking.computerName must be null, got ${toString workCfg.networking.computerName}"
    )
    (lib.optional (workCfg.services.tailscale.enable or false)
      "gala: services.tailscale.enable must be false"
    )
    (lib.optional (workHmCfg.programs.opencode.enable or false)
      "gala: home-manager programs.opencode.enable must be false"
    )
    (lib.optional (workSystemForbidden != [ ])
      "gala: forbidden packages in environment.systemPackages: ${lib.concatStringsSep ", " workSystemForbidden}"
    )
    (lib.optional (workHomebrewForbidden != [ ])
      "gala: forbidden packages in homebrew.{casks,brews}: ${lib.concatStringsSep ", " workHomebrewForbidden}"
    )
    (lib.optional (workHmForbidden != [ ])
      "gala: forbidden packages in home.packages: ${lib.concatStringsSep ", " workHmForbidden}"
    )
    (lib.optional (workHmCfg.home.file.".gmailctl/config.jsonnet".enable or false)
      "gala: home.file must not contain .gmailctl/config.jsonnet"
    )
    (lib.optional (workHmCfg.home.file.".agents/AGENTS.md".enable or false)
      "gala: home.file must not contain .agents/AGENTS.md"
    )
    (lib.optional (nimbusCfg.shpool.personal.enable or false)
      "johnslin@nimbus: shpool.personal.enable must be false"
    )
    (lib.optional (nimbusCfg.dotfiles.nix.extraCaches.enable or true)
      "johnslin@nimbus: dotfiles.nix.extraCaches.enable must be false"
    )
    (lib.optional (nimbusCfg.programs.opencode.enable or false)
      "johnslin@nimbus: programs.opencode.enable must be false"
    )
    (lib.optional (nimbusForbidden != [ ])
      "johnslin@nimbus: forbidden packages in home.packages: ${lib.concatStringsSep ", " nimbusForbidden}"
    )
    (lib.optional (nimbusCfg.home.file.".gmailctl/config.jsonnet".enable or false)
      "johnslin@nimbus: home.file must not contain .gmailctl/config.jsonnet"
    )
    (lib.optional (nimbusCfg.home.file.".agents/AGENTS.md".enable or false)
      "johnslin@nimbus: home.file must not contain .agents/AGENTS.md"
    )
  ];

  # 2. airgap-imports: static scan of work hosts and neutral profiles.
  nixFilesIn =
    relDir:
    let
      entries = builtins.readDir (self + "/${relDir}");
      names = builtins.filter (
        n: entries.${n} == "regular" && lib.hasSuffix ".nix" n
      ) (builtins.attrNames entries);
    in
    map (n: "${relDir}/${n}") names;

  airgapScannedFiles =
    (nixFilesIn "hosts/gala")
    ++ (nixFilesIn "hosts/nimbus")
    ++ [
      "modules/darwin/profiles/base.nix"
      "modules/home/profiles/base.nix"
      "modules/home/profiles/workstation.nix"
      "modules/home/profiles/server.nix"
    ];

  forbiddenImportPatterns = [
    "profiles/personal"
    "darwin/profiles/personal.nix"
    "antigravity.nix"
    "gmailctl.nix"
    "opencode.nix"
    "pi.nix"
    "hermes.nix"
    "herdr.nix"
    "agents.nix"
    "zed.nix"
    "localsend.nix"
    "packages/personal.nix"
    "packages/rclone.nix"
    "services/tailscale.nix"
    "tailscale.nix"
    "mullvad.nix"
  ];

  stripComments =
    text:
    lib.concatStringsSep "\n" (
      map (line: builtins.head (lib.splitString "#" line)) (lib.splitString "\n" text)
    );

  airgapImportFailures = lib.flatten (
    map (
      relPath:
      let
        code = stripComments (builtins.readFile (self + "/${relPath}"));
        hits = builtins.filter (pat: lib.hasInfix pat code) forbiddenImportPatterns;
      in
      map (pat: "${relPath}: forbidden personal import reference '${pat}'") hits
    ) airgapScannedFiles
  );

  # 3. runbooks-sync: every flake host output must appear in docs/runbooks/README.md
  # and in its matching platform runbook.
  runbooksReadme = builtins.readFile (self + "/docs/runbooks/README.md");
  standaloneHmRunbook = builtins.readFile (
    self + "/docs/runbooks/standalone-home-manager-bootstrap.md"
  );
  darwinRunbook = builtins.readFile (self + "/docs/runbooks/nix-darwin-fresh-install.md");
  nixosRunbook = builtins.readFile (self + "/docs/runbooks/nixos-fresh-install.md");
  rpiNixosRunbook = builtins.readFile (self + "/docs/runbooks/rpi-nixos-fresh-install.md");

  nixosHostNames = builtins.attrNames nixosConfigurations;
  darwinHostNames = builtins.attrNames darwinConfigurations;
  homeHostNames = builtins.attrNames homeConfigurations;
  allHostOutputs = nixosHostNames ++ darwinHostNames ++ homeHostNames;

  runbookSyncFailures = lib.flatten [
    (map
      (name: "docs/runbooks/README.md is missing flake output `${name}`")
      (builtins.filter (name: !(lib.hasInfix "`${name}`" runbooksReadme)) allHostOutputs)
    )
    (map
      (name: "docs/runbooks/standalone-home-manager-bootstrap.md is missing homeConfiguration `${name}`")
      (builtins.filter (name: !(lib.hasInfix "`${name}`" standaloneHmRunbook)) homeHostNames)
    )
    (map
      (name: "docs/runbooks/nix-darwin-fresh-install.md is missing darwinConfiguration `${name}`")
      (builtins.filter (name: !(lib.hasInfix "`${name}`" darwinRunbook)) darwinHostNames)
    )
    (map
      (
        name:
        "docs/runbooks/{nixos,rpi-nixos}-fresh-install.md is missing nixosConfiguration `${name}`"
      )
      (
        builtins.filter (
          name: !(lib.hasInfix "`${name}`" nixosRunbook || lib.hasInfix "`${name}`" rpiNixosRunbook)
        ) nixosHostNames
      )
    )
  ];

  # 4. gmailctl-no-secrets: only tracked non-secret files allowed in modules/home/gmailctl/.
  allowedGmailctlFiles = [
    "AGENTS.md"
    "config.jsonnet"
  ];
  actualGmailctlFiles = builtins.attrNames (builtins.readDir (self + "/modules/home/gmailctl"));
  unexpectedGmailctlFiles = builtins.filter (
    f: !(builtins.elem f allowedGmailctlFiles)
  ) actualGmailctlFiles;

  mkPureCheck =
    pkgs: name: failures:
    if failures != [ ] then
      throw "${name} failed:\n - ${lib.concatStringsSep "\n - " failures}"
    else
      pkgs.runCommand name { } ''
        touch "$out"
      '';
in
lib.genAttrs systems (
  system:
  let
    pkgs = nixpkgs.legacyPackages.${system};
  in
  {
    airgap-eval = mkPureCheck pkgs "airgap-eval" airgapEvalFailures;
    airgap-imports = mkPureCheck pkgs "airgap-imports" airgapImportFailures;
    runbooks-sync = mkPureCheck pkgs "runbooks-sync" runbookSyncFailures;
    gmailctl-no-secrets = mkPureCheck pkgs "gmailctl-no-secrets" (
      map (
        f: "modules/home/gmailctl/${f} is not an allowed tracked file (allowed: ${lib.concatStringsSep ", " allowedGmailctlFiles})"
      ) unexpectedGmailctlFiles
    );
  }
)
