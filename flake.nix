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
      in
      {
        devShells.default = pkgs.mkShell {
          name = "manager-mlir-dev";

          buildInputs = with pkgs; [
            # LLVM / MLIR toolchain
            llvmPkgs.mlir
            llvmPkgs.clang
            llvmPkgs.llvm
            llvmPkgs.lld

            # Build system
            cmake
            ninja
            pkg-config

            # TableGen code generation
            llvmPkgs.mlir  # ships mlir-tblgen

            # Dev tools
            python3
            gdb
            valgrind
            clang-tools  # clang-format, clang-tidy

            # For running lit tests
            python3Packages.lit
          ];

          shellHook = ''
            echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
            echo "  Manager-MLIR Development Shell"
            echo "  Corporate dysfunction, now in SSA form."
            echo ""
            echo "  Quick start:"
            echo "    mkdir -p build && cd build"
            echo "    cmake .. -G Ninja -DCMAKE_BUILD_TYPE=RelWithDebInfo"
            echo "    ninja manager-opt"
            echo ""
            echo "  Warning: --ffast-coffee may cause worker instability."
            echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

            export MLIR_DIR="${llvmPkgs.mlir}/lib/cmake/mlir"
            export LLVM_DIR="${llvmPkgs.llvm.dev}/lib/cmake/llvm"
          '';
        };

        packages.default = pkgs.stdenv.mkDerivation {
          pname = "manager-mlir";
          version = "0.1.0";
          src = ./.;

          nativeBuildInputs = with pkgs; [
            cmake
            ninja
            python3
          ];

          buildInputs = with pkgs; [
            llvmPkgs.mlir
            llvmPkgs.llvm
            llvmPkgs.clang
          ];

          cmakeFlags = [
            "-G Ninja"
            "-DCMAKE_BUILD_TYPE=Release"
            "-DCMAKE_C_COMPILER=${llvmPkgs.clang}/bin/clang"
            "-DCMAKE_CXX_COMPILER=${llvmPkgs.clang}/bin/clang++"
            "-DMLIR_DIR=${llvmPkgs.mlir}/lib/cmake/mlir"
            "-DLLVM_DIR=${llvmPkgs.llvm.dev}/lib/cmake/llvm"
          ];
        };
      });
}
