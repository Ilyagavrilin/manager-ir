{
  description = "Manager-MLIR: Corporate Dysfunction in SSA Form";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs = { self, nixpkgs, flake-utils }:
    flake-utils.lib.eachDefaultSystem (system:
      let
        pkgs = nixpkgs.legacyPackages.${system};
        llvmPkgs = pkgs.llvmPackages_18;

        litPkg = pkgs.python3Packages.lit;

        manager-mlir = pkgs.stdenv.mkDerivation {
          pname = "manager-mlir";
          version = "0.1.0";
          src = ./.;

          nativeBuildInputs = [
            pkgs.cmake
            pkgs.ninja
            pkgs.python3
            litPkg
            llvmPkgs.mlir   # provides mlir-tblgen on PATH
          ];

          buildInputs = [
            llvmPkgs.mlir
            llvmPkgs.llvm
            llvmPkgs.clang
          ];

          cmakeFlags = [
            "-DCMAKE_BUILD_TYPE=Release"
            "-DCMAKE_C_COMPILER=${llvmPkgs.clang}/bin/clang"
            "-DCMAKE_CXX_COMPILER=${llvmPkgs.clang}/bin/clang++"
            "-DMLIR_DIR=${llvmPkgs.mlir.dev}/lib/cmake/mlir"
            "-DLLVM_DIR=${llvmPkgs.llvm.dev}/lib/cmake/llvm"
            "-DLLVM_EXTERNAL_LIT=${litPkg}/bin/lit"
          ];

          doCheck = true;
          checkTarget = "check-manager-mlir";
        };
      in
      {
        packages.default = manager-mlir;

        devShells.default = pkgs.mkShell {
          name = "manager-mlir-dev";

          buildInputs = [
            llvmPkgs.mlir
            llvmPkgs.clang
            llvmPkgs.llvm
            pkgs.cmake
            pkgs.ninja
            pkgs.python3
            pkgs.python3Packages.lit
            pkgs.just
          ];

          shellHook = ''
            export MLIR_DIR="${llvmPkgs.mlir.dev}/lib/cmake/mlir"
            export LLVM_DIR="${llvmPkgs.llvm.dev}/lib/cmake/llvm"
            echo "Manager-MLIR dev shell. Run: just build"
          '';
        };
      });
}
