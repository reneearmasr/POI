# Genera preview/index.html a partir de index.html con datos de ejemplo
import sys, pathlib
root = pathlib.Path(sys.argv[1])
s = (root / 'index.html').read_text()
s = s.replace('<script src="config.js"></script>', '<script src="mock.js"></script><script>window.POI_CONFIG={url:"https://demo.invalid",key:"demo"};</script>', 1)
(root / 'preview' / 'index.html').write_text(s)
