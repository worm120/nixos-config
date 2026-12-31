{ lib, stdenvNoCC, fetchurl, unzip }:

# 固定 1.8.24：与 mihomo 1.19.24 的 REALITY 握手兼容（26.x 会 authentication failed）。
# 上游从 v25.3.6 起改用 YY.M.D 日期版本号；nixpkgs 里现在是 26.x，不能用。
stdenvNoCC.mkDerivation rec {
  pname = "xray";
  version = "1.8.24";

  src = fetchurl {
    url = "https://github.com/XTLS/Xray-core/releases/download/v${version}/Xray-linux-64.zip";
    hash = "sha256-R6hgeH6CNHSjWNa8pTZUffbdCLacbeSC6pKp5+j4lpw=";
  };

  nativeBuildInputs = [ unzip ];

  # 官方 zip 里 xray/geoip.dat/... 是平铺的（没有顶层目录），stdenv 默认 unpack 会报
  # "unpacker appears to have produced no directories"，所以自己解包。
  unpackPhase = ''
    runHook preUnpack
    unzip -q "$src"
    runHook postUnpack
  '';
  sourceRoot = ".";

  installPhase = ''
    runHook preInstall
    mkdir -p $out/bin $out/share/xray
    install -m755 xray $out/bin/xray
    install -m644 geoip.dat geosite.dat $out/share/xray/
    runHook postInstall
  '';

  meta = {
    description = "Xray-core (pinned 1.8.24 for mihomo 1.19.24 REALITY compatibility)";
    license = lib.licenses.mpl20;
    platforms = [ "x86_64-linux" ];
    mainProgram = "xray";
  };
}
