#pragma once
// ============================================================================
// ProcesadorDatos.h
// Interfaz ABI hibrida (__cdecl / extern "C") entre C++ y MASM x86 (32 bits)
// Asignatura: Lenguajes de Interfaz (SCC-1014) - Unidad 4
// Proyecto: Estacion de monitoreo (simulado con USB)
// ============================================================================

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

    // Punto de entrada al motor de monitoreo en Ensamblador MASM x86 (EstacionUSB.asm)
    void __cdecl EjecutarEstacionASM(void);

    // Rutina auxiliar en Ensamblador para escribir una linea con Gotoxy y SetTextColor
    void __cdecl ImprimirLineaConsolaASM(uint8_t fila, uint32_t colorAttr, const char* texto);

    // Analiza el contenido crudo de sensor.ini leido desde la USB.
    // Retorna 1 si el perfil es valido, 0 si hay error de sintaxis o faltan campos.
    int __cdecl ParsearSensorIni_C(
        const char* buffer,
        uint32_t bytesLeidos,
        char* sitioOut,
        uint32_t maxSitio,
        uint32_t* intervaloOut
    );

    // Analiza el contenido crudo de lecturas.csv leido desde la USB.
    // Verifica el encabezado "temperatura_c" y almacena las mediciones en orden.
    // Retorna la cantidad de lecturas validas (>0), o 0 si el archivo es invalido/vacio.
    int __cdecl ParsearLecturasCsv_C(
        const char* buffer,
        uint32_t bytesLeidos
    );

    // Devuelve el total de lecturas cargadas en memoria en la sesion actual.
    int __cdecl ObtenerTotalLecturas_C(void);

    // Copia en tempOut la cadena de temperatura correspondiente al indice [0..N-1].
    // Retorna 1 si el indice es valido, 0 en caso contrario.
    int __cdecl ObtenerLecturaPorIndice_C(
        int indice,
        char* tempOut,
        uint32_t maxTemp
    );

    // Formatea el mensaje de consola "Lectura N: XX.X C" en lineaOut.
    void __cdecl FormatearLineaLectura_C(
        int numeroLectura,
        const char* tempStr,
        char* lineaOut,
        uint32_t maxLinea
    );

    // Construye el contenido completo de resultados.csv en outBuffer.
    // Retorna la cantidad exacta de bytes generados para escribir en disco.
    uint32_t __cdecl GenerarResultadosCsv_C(
        const char* sitio,
        char* outBuffer,
        uint32_t maxBuffer
    );

#ifdef __cplusplus
}
#endif
