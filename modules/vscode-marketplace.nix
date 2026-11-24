# VS Code extensions that nixpkgs does not package, pinned from the Marketplace.
{ lib, pkgs }:
let
  refs = [
    { publisher = "calebporzio"; name = "better-phpunit"; version = "1.6.2"; hash = "sha256-sa3/hmVu7RSOIzRCunMpPFEdTkn/s0eGvlgw/Qgu+J8="; }
    { publisher = "xdebug"; name = "php-pack"; version = "1.0.3"; hash = "sha256-a7JEfAtU8labx0NgVcE9Hmagu18+8xipnb/Vw/2PpR0="; }
    { publisher = "phplasma"; name = "csv-to-table"; version = "1.4.1"; hash = "sha256-npe7cQ4lAZr8HCyQSJmVsCDUJcOhGhL6y1QtUtqUY50="; }
    { publisher = "mefisto04"; name = "csv-viewer"; version = "0.0.2"; hash = "sha256-V7n3AJluARWNhWCnqolFS5TW04SbmH6R/03eHiPmmKg="; }
    { publisher = "clemenspeters"; name = "format-json"; version = "1.0.3"; hash = "sha256-r4IFZJsvLGtLQjOvXootjIB/Epuvst4CtO7laf4u9D8="; }
    { publisher = "laravel"; name = "vscode-laravel"; version = "2.0.1"; hash = "sha256-oiknaPXmScZBhheVmnWmE+P2gmJvugd8YrHEr53K9Vg="; }
    { publisher = "techer"; name = "open-in-browser"; version = "3.1.1"; hash = "sha256-XyofLq+JXMXzBW4YhRE9ZHpXn4/9PAOuMpOIB5itqHU="; }
    { publisher = "ms-playwright"; name = "playwright"; version = "1.1.19"; hash = "sha256-N2U+KvmqslmjXSpHovIbT/iVbSV6JrTu1UsoiolW9/Y="; }
    { publisher = "alexcvzz"; name = "vscode-sqlite"; version = "0.14.1"; hash = "sha256-jOQkRgBkUwJupD+cRo/KRahFRs82X3K49DySw6GlU8U="; }
    { publisher = "thenouillet"; name = "symfony-vscode"; version = "1.0.2"; hash = "sha256-3EXI5gsKMtnJrzn2OhcCpJ5jKEmZuEXB+nN6HWdNaWE="; }
    { publisher = "whatwedo"; name = "twig"; version = "1.0.2"; hash = "sha256-+SLKnSRAZxi2jLQQ3c0RUGXyTcZypkWmqrew9MATpTQ="; }
    { publisher = "adriandoescoding"; name = "http"; version = "3.0.2"; hash = "sha256-u+4BIL/51RKaGKHuuqN+dhHAm6DRIgSU8bZwqBZJiqs="; }
    { publisher = "coderabbit"; name = "coderabbit-vscode"; version = "0.26.2"; hash = "sha256-U9HlsJh/29qisEZeJRVV4WuIEcpaNjE0GOxPU/u0j88="; }
    { publisher = "devsense"; name = "composer-php-vscode"; version = "1.76.19502"; hash = "sha256-FRc1xvOgYgTeIzuHYE8DaoUtEBwx1qbOyj94cLmTIDY="; }
    { publisher = "devsense"; name = "intelli-php-vscode"; version = "0.3.18710"; arch = "linux-arm64"; executables = [ "out/server/intelliphp.ls" ]; hash = "sha256-DyDVijO2jznYlUVAOjvKNTKax7f2y0LhLllpVHhe7dw="; }
    { publisher = "devsense"; name = "phptools-vscode"; version = "1.76.19502"; arch = "linux-arm64"; executables = [ "out/server/devsense.php.ls" ]; hash = "sha256-0Y4ZtpUyCFmxtVPAcmJTUOxbmpsBZRBjZf/zpWIZxAc="; }
    { publisher = "devsense"; name = "profiler-php-vscode"; version = "1.76.19502"; hash = "sha256-ffFsPVwfJqDftjUztYG3BqcYO5QsctUawFlPiealLjE="; }
    { publisher = "mkloubert"; name = "vscode-http-client"; version = "0.34.0"; hash = "sha256-QlYuNMDqzPkwPcLFPsFQNGKIE9r6DhZuRHfHXwobEog="; }
  ];
in
# `executables` are native binaries the extension would normally chmod itself, which it
# can't in the read-only store. They stay unpatched (.NET single-file bundles break if
# patched) and run through nix-ld (see base.nix).
lib.listToAttrs (map
  (ref:
    let
      id = "${ref.publisher}.${ref.name}";
      extension = pkgs.vscode-utils.extensionFromVscodeMarketplace (removeAttrs ref [ "executables" ]);
    in
    lib.nameValuePair id (if ref ? executables then
      extension.overrideAttrs (old: {
        postInstall = (old.postInstall or "")
          + lib.concatMapStrings (path: "chmod +x $out/share/vscode/extensions/${id}/${path}\n") ref.executables;
      })
    else extension))
  refs)
