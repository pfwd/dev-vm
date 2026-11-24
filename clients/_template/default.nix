# Copy to ~/.config/dev-vm/clients/<client>/default.nix (outside the repo).
# Only set what differs from the defaults.
{ pkgs, ... }:
{
  devVm = {
    # git.email = "you@client.example";

    # desktop = "cinnamon";
    # browser = "chromium";

    # apps.keepassxc = false;

    # Communication apps are off by default.
    # apps.outlook = true;
    # apps.slack = true;
    # apps.teams = true;

    # languages.go = true;

    # packages = with pkgs; [ awscli2 terraform ];

    # All catalogue extensions are on. Turn off what this client doesn't need:
    # vscode.enable = {
    #   ansible = false;       betterPhpunit = false; claude = false;
    #   csvToTable = false;    csvViewer = false;     intelephense = false;
    #   jsonFormatter = false; laravel = false;       liveShare = false;
    #   makefileTools = false; openInBrowser = false; phpDebug = false;
    #   phpPack = false;       playwright = false;    restClient = false;
    #   spellChecker = false;  sqlite = false;        symfony = false;
    #   twig = false;          yaml = false;
    # };

    # Extensions outside the catalogue:
    # vscode.extensions = [ "golang.go" ];
    # vscode.settings."editor.tabSize" = 4;

    # Not for secrets: these values are world-readable in the Nix store.
    # env.AWS_PROFILE = "client";
  };
}
