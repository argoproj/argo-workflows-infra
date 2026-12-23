{ pkgs ? import <nixpkgs> {} }:

pkgs.mkShell {
  packages = [
    pkgs.opentofu
    pkgs.oci-cli
    pkgs.kubectl
  ];
}
