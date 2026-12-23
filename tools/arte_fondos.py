#!/usr/bin/env python3
"""Convierte los fondos ilustrados de tools/arte/fondos/*.png (o .jpeg/.jpg) a TGA listos para WoW.

Los PNG de origen se normalizan a 720x968 (proporcion 360:484) si hace falta,
y los TGA de salida en Media/Cards/<clave>.tga se guardan en 512x512, RGBA 32 bits
sin compresion RLE y con origen abajo-izquierda (estandar de WoW).
"""
import struct
from pathlib import Path

from PIL import Image, ImageOps

ROOT = Path(__file__).resolve().parents[1]
DIR_ORIGEN = ROOT / "tools" / "arte" / "fondos"
DIR_DESTINO = ROOT / "Media" / "Cards"
CLAVES = ("now", "inventory", "trading", "zones", "craft", "plain")
TAM_PNG = (720, 968)  # 360:484
TAM_TGA = (512, 512)
# El dibujo se funde con el marrón de las fichas de oficio para que no compita con el texto.
FONDO = (26, 16, 8, 255)
FUERZA = 0.25
# La de Fabricar es de trazo fino y ya apagado: necesita más presencia para verse igual.
FUERZA_POR_CLAVE = {"craft": 0.6}


def guardar_tga_rgba_sin_rle(imagen: Image.Image, destino: Path) -> None:
    """Guarda una imagen RGBA como TGA 32 bits sin compresion, origen abajo-izquierda."""
    rgba = imagen.convert("RGBA")
    ancho, alto = rgba.size
    # Cabecera TGA de 18 bytes:
    # id_len=0, cmap_type=0, img_type=2 (uncompressed true-color),
    # cmap_spec=5 bytes a 0, x_origin=0, y_origin=0, width, height, bpp=32,
    # descriptor=0x08 (8 bits alpha, origen abajo-izquierda: bit 5 = 0)
    cabecera = struct.pack(
        "<BBBHHBHHHHBB",
        0, 0, 2,
        0, 0, 0,
        0, 0, ancho, alto,
        32, 0x08,
    )
    # Orden de filas abajo-izquierda y canales BGRA
    r, g, b, a = rgba.split()
    bgra = Image.merge("RGBA", (b, g, r, a)).transpose(Image.FLIP_TOP_BOTTOM)
    destino.write_bytes(cabecera + bgra.tobytes())


def main() -> int:
    DIR_DESTINO.mkdir(parents=True, exist_ok=True)
    for clave in CLAVES:
        origen = DIR_ORIGEN / f"{clave}.png"
        # Nano Banana entrega JPEG: se pasa a PNG de origen y se retira el JPEG.
        jpeg = next((DIR_ORIGEN / f"{clave}{ext}" for ext in (".jpeg", ".jpg") if (DIR_ORIGEN / f"{clave}{ext}").is_file()), None)
        if not origen.is_file() and jpeg is None:
            print(f"Falta {origen}")
            return 1
        with Image.open(origen if origen.is_file() else jpeg) as im:
            im = im.convert("RGBA")
            if im.size != TAM_PNG or not origen.is_file():
                im = ImageOps.fit(im, TAM_PNG, method=Image.LANCZOS)
                im.save(origen, format="PNG")
        if jpeg is not None and origen.is_file():
            jpeg.unlink()
        with Image.open(origen) as im:
            im = im.convert("RGBA")
            estirada = im.resize(TAM_TGA, Image.LANCZOS)
            estirada = Image.blend(Image.new("RGBA", TAM_TGA, FONDO), estirada, FUERZA_POR_CLAVE.get(clave, FUERZA))
            destino = DIR_DESTINO / f"{clave}.tga"
            guardar_tga_rgba_sin_rle(estirada, destino)
            print(f"Generado {destino.relative_to(ROOT)} desde {origen.relative_to(ROOT)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
