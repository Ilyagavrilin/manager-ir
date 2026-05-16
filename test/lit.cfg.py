import lit.formats
import os

config.name = 'Manager-MLIR'
config.test_format = lit.formats.ShTest(True)
config.suffixes = ['.mlir']
config.test_source_root = os.path.dirname(__file__)
config.test_exec_root = os.path.join(config.obj_root, 'test')

# Add the build tools directory to PATH.
config.environment['PATH'] = os.path.pathsep.join([
    os.path.join(config.llvm_tools_dir, 'bin'),
    os.path.join(config.obj_root, 'tools', 'manager-opt'),
    config.environment['PATH'],
])

config.substitutions.append(('%manager_opt', os.path.join(
    config.obj_root, 'tools', 'manager-opt', 'manager-opt')))
