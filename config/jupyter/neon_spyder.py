"""Neon Vim Ultimate: los paneles de Spyder dentro del kernel (en Neovim: \\v, \\V y \\p).

- _neon.variables(): explorador de variables (nombre, tipo, tamaño y valor).
- _neon.export(obj, ruta): DataFrame, Series, array o lista a CSV, para verlo en VisiData.
- Gráficos: cada imagen que muestra el kernel (matplotlib, seaborn...) se guarda en
  <datos de Neon>/plots, como el panel Plots de Spyder.

El kernel neon-ds la carga al arrancar (PYTHONSTARTUP en su kernel.json). En otro kernel, Neovim
la carga la primera vez que la usas. Solo usa la biblioteca estándar; pandas, numpy y polars
se aprovechan si están.
"""


def _neon_setup():
    import base64
    import csv
    import os
    import sys
    import time
    import types
    from pathlib import Path

    ip = get_ipython()  # noqa: F821 (lo define IPython)
    if ip is None:
        return None

    def data_dir():
        if sys.platform == "win32":
            base = os.environ.get("LOCALAPPDATA") or Path.home() / "AppData" / "Local"
        else:
            base = os.environ.get("XDG_DATA_HOME") or Path.home() / ".local" / "share"
        return Path(base) / "neon"

    plots = Path(os.environ.get("NEON_PLOTS_DIR") or data_dir() / "plots")
    keep = 300  # gráficos que se guardan (los más viejos se borran)

    def size(v):
        shape = getattr(v, "shape", None)
        if isinstance(shape, tuple):
            return "×".join(map(str, shape))
        if isinstance(v, (str, bytes, list, tuple, dict, set, frozenset, range)):
            return str(len(v))
        return ""

    def preview(v):
        try:
            if hasattr(v, "columns") and hasattr(v, "dtypes"):  # DataFrame de pandas o polars
                return "columnas: " + ", ".join(map(str, list(v.columns)[:8]))
            if hasattr(v, "dtype") and hasattr(v, "shape"):  # array de numpy, Series
                return f"dtype {v.dtype}"
            text = repr(v)
        except Exception as e:  # un __repr__ roto no rompe el explorador
            text = f"<{type(e).__name__}>"
        text = " ".join(text.split())
        return text if len(text) <= 70 else text[:67] + "..."

    skip_types = (types.ModuleType, types.FunctionType, types.BuiltinFunctionType, types.MethodType, type)

    last = [b""]

    def save_image(data):
        raw = base64.b64decode(data) if isinstance(data, str) else data
        if raw == last[0]:  # la misma figura como resultado y como display: se guarda una vez
            return
        last[0] = raw
        plots.mkdir(parents=True, exist_ok=True)
        stamp = time.strftime("%Y%m%d-%H%M%S")
        n = 1
        while (plots / f"{stamp}-{n}.png").exists():
            n += 1
        (plots / f"{stamp}-{n}.png").write_bytes(raw)
        old = sorted(plots.glob("*.png"))
        for f in old[: max(0, len(old) - keep)]:
            f.unlink(missing_ok=True)

    def capture(fmt):
        try:
            png = (fmt or {}).get("image/png")
            if png:
                save_image(png)
        except Exception:
            pass  # guardar el gráfico nunca debe romper la celda

    class Neon:
        """Lo que piden \\v, \\V y \\p desde Neovim"""

        plots_dir = plots

        def variables(self):
            hidden = set(getattr(ip, "user_ns_hidden", {}))
            rows = []
            for name, v in sorted(ip.user_ns.items()):
                if name.startswith("_") or name in hidden or isinstance(v, skip_types):
                    continue
                rows.append((name, type(v).__name__, size(v), preview(v)))
            if not rows:
                print("Sin variables todavía")
                return
            head = ("Nombre", "Tipo", "Tamaño", "Valor")
            widths = [max(len(r[i]) for r in [head, *rows]) for i in range(3)]

            def line(r):
                return "  ".join(c.ljust(w) for c, w in zip(r[:3], widths)) + "  " + r[3]

            print(line(head))
            print(line(tuple("─" * w for w in widths) + ("─" * 5,)))
            for r in rows:
                print(line(r))

        def export(self, obj, path):
            path = Path(path)
            path.parent.mkdir(parents=True, exist_ok=True)
            tmp = path.with_suffix(".tmp")  # Neovim espera el .csv completo
            if hasattr(obj, "write_csv"):  # polars
                obj.write_csv(tmp)
            elif hasattr(obj, "to_csv"):  # pandas
                obj.to_csv(tmp)
            elif hasattr(obj, "tolist") and hasattr(obj, "ndim"):  # numpy
                rows = obj.tolist() if obj.ndim > 1 else [[x] for x in obj.tolist()]
                with open(tmp, "w", newline="", encoding="utf-8") as f:
                    csv.writer(f).writerows(rows)
            else:
                with open(tmp, "w", newline="", encoding="utf-8") as f:
                    if isinstance(obj, dict):
                        csv.writer(f).writerows([("clave", "valor"), *obj.items()])
                    elif obj and isinstance(obj, (list, tuple)) and isinstance(obj[0], dict):
                        w = csv.DictWriter(f, fieldnames=list(obj[0]))
                        w.writeheader()
                        w.writerows(obj)
                    elif isinstance(obj, (list, tuple, set)):
                        csv.writer(f).writerows(x if isinstance(x, (list, tuple)) else [x] for x in obj)
                    else:
                        raise TypeError(f"no sé exportar {type(obj).__name__} a CSV")
            os.replace(tmp, path)
            print(f"{path.name}: listo para VisiData")

    # Cada imagen que publica el kernel (display() y el resultado de la celda) queda en plots/
    pub = ip.display_pub
    if not getattr(pub, "_neon", False):
        publish = pub.publish

        def publish_and_keep(data, *args, **kwargs):
            capture(data)
            return publish(data, *args, **kwargs)

        pub.publish = publish_and_keep
        pub._neon = True
    hook = ip.displayhook
    if not getattr(hook, "_neon", False):
        write = hook.write_format_data

        def write_and_keep(format_dict, *args, **kwargs):
            capture(format_dict)
            return write(format_dict, *args, **kwargs)

        hook.write_format_data = write_and_keep
        hook._neon = True
    return Neon()


if "_neon" not in globals():
    _neon = _neon_setup()
del _neon_setup
