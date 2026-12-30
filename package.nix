{
  lib,
  coreutils,
  gawk,
  gh,
  gh-stack,
  git,
  gnugrep,
  gnused,
  jq,
  nix,
  project,
  util-linux,
  worktrunk,
  writeShellApplication,
}:
writeShellApplication {
  name = "kata";
  runtimeInputs = [
    coreutils
    gawk
    gh
    gh-stack
    git
    gnugrep
    gnused
    jq
    nix
    project
    util-linux
    worktrunk
  ];
  bashOptions = [
    "errexit"
    "pipefail"
  ];
  runtimeEnv.KATA_GUIDES = ./skills/kata;
  excludeShellChecks = [ "SC2329" ];
  text = lib.concatMapStrings builtins.readFile [
    ./src/common.sh
    ./src/start.sh
    ./src/stack.sh
    ./src/sprint.sh
    ./src/ship.sh
    ./src/status.sh
    ./src/finish.sh
    ./src/remove.sh
    ./src/guide.sh
    ./src/kata.sh
  ];
  meta = {
    description = "How work moves from a goal to a merged change";
    license = lib.licenses.mpl20;
  };
}
