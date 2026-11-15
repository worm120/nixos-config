# shader-language-server（antaalt/shader-sense，Rust）：GLSL/HLSL/WGSL 的 LSP。
# 在本机的分工里它**只负责诊断**：GLSL 诊断走 glslang（等于真编译器校验），
# 解析/符号用 tree-sitter；补全/hover/跳转/格式化仍归 glsl_analyzer，上色归 glsld。
# 上游只发预编译产物、nixpkgs 没有 → 包 GitHub release 的 x86_64-linux zip。
# zip 里的 libdxcompiler.so / libdxil.so 只有 HLSL(DXC) 用得到，本机不写 HLSL 就不装
# （缺它们时服务端只往 stderr 打一行 "Failed to instantiate DXC … Fallback to glslang instead."）。
{
  lib,
  stdenv,
  fetchurl,
  unzip,
  autoPatchelfHook,
}:

stdenv.mkDerivation (finalAttrs: {
  pname = "shader-language-server";
  version = "1.6.2";

  src = fetchurl {
    url = "https://github.com/antaalt/shader-sense/releases/download/v${finalAttrs.version}/shader-language-server-x86_64-unknown-linux-gnu.zip";
    hash = "sha256-W3JBhgi2HYXa1d+uVOa8g/KTFBFLOvD+qaOnOtiLGok=";
  };

  dontUnpack = true;
  nativeBuildInputs = [
    unzip
    autoPatchelfHook
  ];
  buildInputs = [ stdenv.cc.cc.lib ];

  installPhase = ''
    runHook preInstall
    mkdir -p $out/bin
    unzip -q $src -d $out/bin shader-language-server
    chmod +x $out/bin/shader-language-server
    runHook postInstall
  '';

  meta = {
    description = "Shader language server (GLSL/HLSL/WGSL) with glslang validation";
    homepage = "https://github.com/antaalt/shader-sense";
    license = lib.licenses.mit;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
    mainProgram = "shader-language-server";
  };
})
