# glsld：GLSL 语言服务器（给 nvim 提供语义高亮 semanticTokens + references）。
# 上游只发预编译二进制、nixpkgs 里没有这个包，所以这里包 release 里的 x86_64-linux 构建；
# 它链接 glibc / libstdc++，用 autoPatchelfHook 把 /lib64/ld-linux 换成 nix 的 loader。
# 用途见 ~/.config/nvim/lua/plugins/lsp.lua 的 opts.servers.glsld：只负责语义 token 和
# 同名符号（references），补全/hover/跳转仍归 pkgs.glsl_analyzer（glsld 没有诊断和格式化）。
{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
}:

stdenv.mkDerivation (finalAttrs: {
  pname = "glsld";
  version = "0.3.0";

  src = fetchurl {
    url = "https://github.com/daiyousei-qz/glsld/releases/download/${finalAttrs.version}/glsld";
    hash = "sha256-RYdZo8+LwDTM5DlxBkwtKHYC/v5/471i/0QtNiG4X+g=";
  };

  dontUnpack = true;
  nativeBuildInputs = [ autoPatchelfHook ];
  buildInputs = [ stdenv.cc.cc.lib ];

  installPhase = ''
    runHook preInstall
    install -Dm755 $src $out/bin/glsld
    runHook postInstall
  '';

  meta = {
    description = "Experimental GLSL language server with semantic tokens";
    homepage = "https://github.com/daiyousei-qz/glsld";
    license = lib.licenses.mit;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
    mainProgram = "glsld";
  };
})
