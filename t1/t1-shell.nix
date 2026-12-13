{ pkgs ? null }:
let
  # Use the exact nixpkgs pinned by /etc/nixos, so libs match the host system.
  f = builtins.getFlake "/etc/nixos";
  p = f.inputs.nixpkgs.legacyPackages.x86_64-linux;
in
p.mkShell {
  buildInputs = with p; [
    autoconf automake libtool pkg-config
    libzip libusb1 openssl curl zlib readline
    python3 gnumake gcc patch git which file findutils gnused gnugrep gawk
  ];
}
