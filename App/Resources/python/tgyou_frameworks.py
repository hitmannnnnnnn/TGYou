"""分发包扩展独立签名，模拟器及侧载继续使用标准加载器。"""
import sys
import os
import importlib.machinery
import importlib.util


class FrameworkFinder:
    @staticmethod
    def find_spec(fullname, path=None, target=None):
        if path is not None or not fullname.isidentifier():
            return None
        name = 'PyExt' + fullname.replace('_', 'X')
        binary = os.path.join(os.path.dirname(os.environ['PYTHONHOME']),
                              'Frameworks', name + '.framework', name)
        if os.path.isfile(binary):
            loader = importlib.machinery.ExtensionFileLoader(fullname, binary)
            return importlib.util.spec_from_file_location(fullname, binary, loader=loader)


if 'PYTHONHOME' in os.environ:
    sys.meta_path.insert(0, FrameworkFinder)
