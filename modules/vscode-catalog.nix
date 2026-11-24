# Every managed VS Code extension. All are on by default; switch them per client
# with devVm.vscode.enable.<key>. Anything in `requires` is installed alongside it.
{
  ansible = {
    id = "redhat.ansible";
    requires = [ "ms-python.python" "ms-python.vscode-python-envs" "redhat.vscode-yaml" ];
  };
  betterPhpunit.id = "calebporzio.better-phpunit";
  claude.id = "anthropic.claude-code";
  csvToTable.id = "phplasma.csv-to-table";
  csvViewer.id = "mefisto04.csv-viewer";
  intelephense.id = "bmewburn.vscode-intelephense-client";
  jsonFormatter.id = "clemenspeters.format-json";
  laravel.id = "laravel.vscode-laravel";
  liveShare.id = "ms-vsliveshare.vsliveshare";
  makefileTools.id = "ms-vscode.makefile-tools";
  openInBrowser.id = "techer.open-in-browser";
  phpDebug.id = "xdebug.php-debug";
  phpPack = {
    id = "xdebug.php-pack";
    requires = [ "xdebug.php-debug" ];
  };
  playwright.id = "ms-playwright.playwright";
  restClient.id = "humao.rest-client";
  spellChecker.id = "streetsidesoftware.code-spell-checker";
  sqlite.id = "alexcvzz.vscode-sqlite";
  symfony.id = "thenouillet.symfony-vscode";
  twig.id = "whatwedo.twig";
  yaml.id = "redhat.vscode-yaml";
}
