{
  packages,
  skills,
}:
{
  config,
  lib,
  options,
  pkgs,
  ...
}:
let
  cfg = config.programs.kata;
  has = name: options.programs ? ${name};
  enabled = name: has name && config.programs.${name}.enable;
  context = lib.mkAfter cfg.context;
  appendContext =
    name: option: value:
    lib.optionalAttrs (has name && options.programs.${name} ? ${option}) {
      programs.${name} = lib.mkIf (enabled name && cfg.context != "") value;
    };
in
{
  options.programs.kata = {
    enable = lib.mkEnableOption "Kata work delivery CLI and coding-agent context";
    skills = lib.mkOption {
      type = lib.types.attrsOf lib.types.path;
      readOnly = true;
      default = skills;
      description = "Kata's delivery skill, by skill directory name.";
    };
    context = lib.mkOption {
      type = lib.types.lines;
      default = "Deliver every change with `kata`: load the `kata` skill, or run `kata guide route`, before the first write, commit, push, or merge.";
      description = "Delivery instructions appended to each enabled coding agent harness.";
    };
  };

  config = lib.mkIf cfg.enable (
    lib.mkMerge [
      {
        home.packages = [
          packages.${pkgs.stdenv.hostPlatform.system}.kata
        ];
      }
      (appendContext "opencode" "context" { inherit context; })
      (appendContext "claude-code" "context" { inherit context; })
      (appendContext "codex" "context" { inherit context; })
      (appendContext "antigravity-cli" "context" { context.AGENTS = context; })
      (appendContext "kiwari" "interactiveContext" { interactiveContext = context; })
    ]
  );
}
