# Estacion de Monitoreo USB (Programacion Hibrida C++ / MASM x86)

**Tecnologico Nacional de Mexico - Campus Culiacan**  
**Asignatura:** Lenguajes de Interfaz (SCC-1014) — Unidad 4: Programacion de dispositivos  
**Docente:** Dr. Jose Luis Medina Jimenez  
**Integrante:** Angulo Martinez Juan Jose (24170471)

## Descripcion del proyecto

Sistema hibrido desarrollado en **Ensamblador MASM x86 (32 bits con Irvine32)** y **C++** que monitorea en tiempo real la conexion fisica de una memoria USB, valida el perfil de configuracion (`sensor.ini`), lee mediciones simuladas de temperatura (`lecturas.csv`), las despliega secuencialmente en un renglon fijo de la consola con codificacion de color por estado y guarda los resultados consolidados en `resultados.csv` dentro de la misma unidad USB.

## Estructura del repositorio

| Ruta | Descripcion |
|---|---|
| `EstacionMonitoreo.sln` | Solucion de Visual Studio (Win32 / x86) |
| `EstacionMonitoreo.vcxproj` | Configuracion de compilacion hibrida (MSVC C++ + MASM + Irvine32) |
| `MainHibrido.cpp` | Modulo C++: punto de entrada, analisis sintactico de `.ini`/`.csv` y formateo de salida |
| `ProcesadorDatos.h` | Cabecera de interfaz ABI (`extern "C"` / `__cdecl`) entre C++ y Ensamblador |
| `EstacionUSB.asm` | Modulo MASM x86: deteccion de unidades (`GetLogicalDrives` + bits), E/S de archivos Win32/Irvine32, control de consola (`Gotoxy`, `SetTextColor`) y temporizacion (`Delay`) |
| `usb_raiz/sensor.ini` | Archivo de perfil de prueba para copiar a la raiz de la memoria USB |
| `usb_raiz/lecturas.csv` | Archivo de mediciones de entrada para copiar a la raiz de la memoria USB |
| `usb_raiz/resultados.csv` | Ejemplo de salida generada en la memoria USB tras una sesion exitosa |
| `docs/Guia_demostracion_y_pruebas.md` | Protocolo de pruebas y checklist para la demostracion en vivo |

## Requisitos de compilacion y ejecucion

1. **Visual Studio 2019 / 2022** con la carga de trabajo *Desarrollo para el escritorio con C++* (incluye `ml.exe` / MASM).
2. **Libreria Irvine32** instalada en `C:\Irvine\` (`Irvine32.inc`, `SmallWin.inc`, `Irvine32.lib`).
3. Abrir `EstacionMonitoreo.sln`, seleccionar configuracion **Debug** y plataforma **x86** (`Win32`).
4. Compilar con `Ctrl + Shift + B` y ejecutar con `Ctrl + F5` teniendo la memoria USB inicialmente desconectada.

## Preparacion de la memoria USB para pruebas

Copiar los archivos `usb_raiz/sensor.ini` y `usb_raiz/lecturas.csv` directamente en la **raiz** de la memoria USB fisica (por ejemplo, `E:\sensor.ini` y `E:\lecturas.csv`).

### Estados y colores en consola

| Etapa | Mensaje en consola | Color |
|---|---|---|
| 1. Esperar | `Esperando memoria USB...` | Gris claro sobre negro (`07h`) |
| 2. Detectar | `USB detectada: Tanque_A` | Cian sobre negro (`03h`) |
| 3. Abrir archivo | `Leyendo archivo...` | Blanco sobre azul (`1Fh`) |
| 4. Mostrar lecturas | `Lectura 1: 24.6 C` (actualiza mismo renglon) | Verde claro sobre negro (`0Ah`) |
| 5. Guardar y finalizar | `Proceso terminado. Puede retirar la USB.` | Verde claro sobre negro (`0Ah`) |
| 6. Volver a esperar | Al retirar la USB regresa a `Esperando memoria USB...` | Gris claro sobre negro (`07h`) |
| Error de archivo | `Error al abrir lecturas.csv` / `Error al escribir resultados.csv` | Rojo claro sobre negro (`0Ch`) |
