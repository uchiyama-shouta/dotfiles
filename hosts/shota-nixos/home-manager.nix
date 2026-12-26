{ pkgs, ... }:
{
  imports = [
    ../common/home-manager.nix
    ../../sandbox
    ../../orca
  ];
  home = {
    username = "shota";
    homeDirectory = "/home/shota";
    packages = with pkgs; [
      nerd-fonts.hack
    ];
  };
  programs.firefox = {
    enable = true;
    configPath = ".mozilla/firefox";
  };
}
