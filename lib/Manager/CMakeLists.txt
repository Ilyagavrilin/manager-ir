add_mlir_library(MLIRManagerDialect
  ManagerDialect.cpp
  ManagerOps.cpp
  ManagerTypes.cpp

  ADDITIONAL_HEADER_DIRS
    ${PROJECT_SOURCE_DIR}/include/Manager

  DEPENDS
    MLIRManagerDialectIncGen
    MLIRManagerPassesIncGen
    MLIRManagerInterfacesIncGen
    MLIRWorkerDialectIncGen
    MLIRJiraDialectIncGen

  LINK_LIBS PUBLIC
    MLIRWorkerDialect
    MLIRJiraDialect
    MLIRIR
    MLIRSupport
    MLIRPass
    MLIRTransformUtils
    MLIRAnalysis
    MLIRFuncDialect
)

add_subdirectory(Passes)
