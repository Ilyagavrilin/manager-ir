add_mlir_library(MLIRManagerPasses
  PassRegistration.cpp
  DevCycleDetector.cpp
  CaffeineToxicityAnalysis.cpp
  MeetingOverheadAnalysis.cpp
  EliminateRedundantMeetings.cpp
  CoffeeSpeculativeBoost.cpp
  SynergyFolding.cpp
  SprintRealism.cpp
  BurnoutPrevention.cpp

  ADDITIONAL_HEADER_DIRS
    ${PROJECT_SOURCE_DIR}/include/Manager

  DEPENDS
    MLIRManagerPassesIncGen

  LINK_LIBS PUBLIC
    MLIRManagerDialect
    MLIRWorkerDialect
    MLIRJiraDialect
    MLIRIR
    MLIRPass
    MLIRTransformUtils
    MLIRAnalysis
)
