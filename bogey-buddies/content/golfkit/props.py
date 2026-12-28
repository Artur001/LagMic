"""The prop registry. A prop is a small function that builds one decoration or gadget; see the files in content/props."""

import importlib
import pkgutil

_builders, _built = {}, {}
broken = {}  # module in content/props -> why it cannot be loaded


def prop(name, file="core"):
    """Decorator: registers a function that fills a prop. `file` is the art file its meshes go to."""

    def register(build):
        if name in _builders:
            raise ValueError(f"prop {name!r} is defined twice")
        _builders[name] = (build, file)
        return build

    return register


def load_all():
    """Imports every module in content/props, which registers their props. A broken one is left out and noted in `broken`:
    a mistake in the props of one world must not stop the work on the others."""
    import props as library

    for module in pkgutil.iter_modules(library.__path__):
        try:
            importlib.import_module(f"props.{module.name}")
        except Exception as error:
            broken[module.name] = f"{type(error).__name__}: {error}"


def names():
    if not _builders:
        load_all()
    return sorted(_builders)


def get_prop(name):
    """The finished prop (built once)."""
    if name not in _built:
        if name not in names():
            raise KeyError(f"there is no prop called {name!r}")
        from .shapes import PropBuilder

        build, file = _builders[name]
        builder = PropBuilder(name, file)
        build(builder)
        _built[name] = builder.finish()
    return _built[name]
