#!/usr/bin/env python3
"""Icono Dropboxink v0.5.9: misma silueta que el logo interno.
Nube completa con base redondeada, separada de caja trapezoidal;
grueso 1-bit para lanzador claro/oscuro. Genera 96 y 512."""
import pathlib
from PIL import Image, ImageDraw
ROOT = pathlib.Path(__file__).resolve().parent.parent

def draw(size):
    SS = 4
    img = Image.new("L", (size * SS, size * SS), 255)
    d = ImageDraw.Draw(img)
    s = size * SS / 96.0
    def X(v): return v * s
    # nube completa: lobulos + base redondeada (sin corte)
    d.ellipse([X(10), X(24), X(46), X(58)], fill=0)
    d.ellipse([X(28), X(8), X(68), X(54)], fill=0)
    d.ellipse([X(52), X(24), X(88), X(58)], fill=0)
    d.rounded_rectangle([X(14), X(36), X(84), X(60)], radius=X(12), fill=0)
    # flecha blanca ancha hacia la caja
    d.rectangle([X(42), X(18), X(56), X(44)], fill=255)
    d.polygon([(X(34), X(42)), (X(64), X(42)), (X(49), X(60))], fill=255)
    # caja trapezoidal separada, interior blanco
    d.polygon([(X(8), X(66)), (X(90), X(66)), (X(83), X(90)), (X(15), X(90))], fill=0)
    d.polygon([(X(17), X(72)), (X(81), X(72)), (X(77), X(84)), (X(21), X(84))], fill=255)
    img = img.resize((size, size), Image.LANCZOS)
    return img.point(lambda v: 0 if v < 160 else 255, mode="1").convert("L")

draw(96).save(ROOT / "app" / "icon.png")
draw(512).save(ROOT / "publish" / "icon-512.png")
print("iconos ok")
