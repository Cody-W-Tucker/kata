{
  description = "Kata: how work moves from a goal to a merged change";

  inputs = {
    nixpkgs.url = "https://flakehub.com/f/NixOS/nixpkgs/0.1";
    # nixperf: ignore[PERF078]
    kiwari = {
      url = "github:Cody-W-Tucker/kiwari";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    { self, ... }@inputs:

    let
      inherit (inputs.nixpkgs) lib;
      hashes = {
        x86_64-linux = "sha256-Y0cJpd89zqC2kirW1IxCbP6SmH8UV8ShPmeKtJFc8as=";
        aarch64-linux = "sha256-23VckSod5UFSuhy3vrzAz3JmNWQW308p5lDfO66Wo4c=";
      };
      installPhase = builtins.readFile ./install-compiler.sh;
      buildPhase = builtins.readFile ./build.sh;
      loadWorkarounds =
        if builtins.pathExists ./workarounds.nix then import ./workarounds.nix else _: { };
      needs = if builtins.pathExists ./needs.nix then import ./needs.nix else { };
      scriptDir = ./scripts;
      perSystem = lib.mapAttrs (
        system: hash:
        let
          pkgs = inputs.nixpkgs.legacyPackages.${system};
          arch = if system == "aarch64-linux" then "arm64" else "x86_64";
          blood = pkgs.stdenvNoCC.mkDerivation (
            final:
            let
              archive = pkgs.fetchurl {
                url = "https://github.com/anomalyco/blood/releases/download/v${final.version}/blood-${final.version}-linux-${arch}.tar.gz";
                inherit hash;
              };
            in
            {
              pname = "blood";
              version = "0.0.30";
              src = archive;
              nativeBuildInputs = [ pkgs.autoPatchelfHook ];
              dontUnpack = true;
              dontStrip = true;
              KATA_OUT = builtins.placeholder "out";
              KATA_ARCHIVE = "${archive}";
              inherit installPhase;
            }
          );
          runtimeInputs = [
            pkgs.coreutils
            pkgs.gawk
            pkgs.gh
            pkgs.gh-stack
            pkgs.git
            pkgs.gnugrep
            pkgs.gnused
            pkgs.jq
            inputs.kiwari.packages.${system}.kiwari
            pkgs.nix
            pkgs.util-linux
            pkgs.worktrunk
          ];
          legacy = pkgs.callPackage ./package.nix {
            inherit (inputs.kiwari.packages.${system}) kiwari;
          };
          kata = pkgs.stdenvNoCC.mkDerivation {
            pname = "kata";
            version = "0.1.0";
            src = self;
            nativeBuildInputs = [
              blood
              pkgs.clang
              pkgs.makeWrapper
            ];
            BLOOD_CPU = "generic";
            KATA_OUT = builtins.placeholder "out";
            KATA_GUIDES = "${self}/skills/kata";
            KATA_RUNTIME_PATH = lib.makeBinPath runtimeInputs;
            KATA_LEGACY_BASH = "${legacy}/bin/kata";
            inherit buildPhase;
            dontInstall = true;
            meta = {
              description = "How work moves from a goal to a merged change";
              license = lib.licenses.mpl20;
            };
          };
          lint = pkgs.writeShellApplication {
            name = "lint";
            runtimeInputs = [
              pkgs.git
              pkgs.shellcheck
            ];
            bashOptions = [
              "errexit"
              "pipefail"
            ];
            text = builtins.readFile (scriptDir + "/lint.sh");
          };
          formatter = pkgs.treefmt.withConfig {
            runtimeInputs = [
              pkgs.nixfmt
              pkgs.shfmt
            ];
            settings = {
              on-unmatched = "info";
              formatter = {
                nixfmt = {
                  command = "nixfmt";
                  includes = [ "*.nix" ];
                };
                shfmt = {
                  command = "shfmt";
                  options = [
                    "--write"
                    "--indent"
                    "2"
                    "--case-indent"
                  ];
                  includes = [
                    "*.sh"
                    "*.bash"
                  ];
                };
              };
            };
          };
        in
        {
          inherit formatter;

          packages = {
            inherit kata lint;
            default = kata;
            turn-check = inputs.kiwari.packages.${system}.turn-check;
            skills = inputs.kiwari.packages.${system}.kiwari;
          };

          checks = {
            inherit kata;
            kiwari = pkgs.runCommandLocal "kiwari-lint" { } ''
              cd ${self}
              ${inputs.kiwari.packages.${system}.lint}/bin/lint
              touch $out
            '';
            formatting = formatter.check self;
          }
          // inputs.kiwari.lib.workaroundChecks {
            inherit pkgs needs;
            today = self.lastModifiedDate;
            workarounds = loadWorkarounds { inherit pkgs; };
          };

          devShells.default = pkgs.mkShellNoCC {
            packages = [
              kata
              blood
              pkgs.clang
              pkgs.git
              inputs.kiwari.packages.${system}.tools
              pkgs.shellcheck
            ];

            env = {
              KATA_GUIDES = "${./skills/kata}";
              KATA_LEGACY_BASH = "${legacy}/bin/kata";
            };

            shellHook = ''
              ${inputs.kiwari.packages.${system}.tools}/bin/kiwari open bash nix
              bash ${./link-skills.sh} ${blood}/bin/share/skill
            '';
          };
        }
      ) hashes;
      output = name: lib.mapAttrs (_: outputs: outputs.${name}) perSystem;
    in
    {
      packages = output "packages";
      checks = output "checks";
      devShells = output "devShells";
      formatter = output "formatter";
    };
}
