// ============================================================================
// MainHibrido.cpp
// Modulo C++ de la Estacion de Monitoreo USB (Arquitectura Hibrida C++ / MASM)
// Tecnologico Nacional de Mexico - Campus Culiacan
// Asignatura: Lenguajes de Interfaz (SCC-1014) | Unidad 4
// Docente: Dr. Jose Luis Medina Jimenez
// Alumno: Angulo Martinez Juan Jose (24170471)
// ============================================================================

#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <cctype>
#include <string>
#include <vector>
#include "ProcesadorDatos.h"

namespace {
    // Almacenamiento en memoria de las mediciones extraidas de lecturas.csv
    std::vector<std::string> g_lecturas;

    std::string Recortar(const std::string& s) {
        size_t inicio = 0;
        while (inicio < s.size() && std::isspace(static_cast<unsigned char>(s[inicio]))) {
            ++inicio;
        }
        size_t fin = s.size();
        while (fin > inicio && std::isspace(static_cast<unsigned char>(s[fin - 1]))) {
            --fin;
        }
        return s.substr(inicio, fin - inicio);
    }

    std::string AMayusculas(std::string s) {
        for (char& c : s) {
            c = static_cast<char>(std::toupper(static_cast<unsigned char>(c)));
        }
        return s;
    }

    bool EsTemperaturaValida(const std::string& token) {
        if (token.empty()) return false;
        size_t i = 0;
        if (token[i] == '+' || token[i] == '-') {
            ++i;
            if (i >= token.size()) return false;
        }
        bool tieneDigito = false;
        bool tienePunto = false;
        for (; i < token.size(); ++i) {
            char c = token[i];
            if (std::isdigit(static_cast<unsigned char>(c))) {
                tieneDigito = true;
            } else if (c == '.' && !tienePunto) {
                tienePunto = true;
            } else {
                return false;
            }
        }
        return tieneDigito;
    }
}

extern "C" int __cdecl ParsearSensorIni_C(
    const char* buffer,
    uint32_t bytesLeidos,
    char* sitioOut,
    uint32_t maxSitio,
    uint32_t* intervaloOut
) {
    if (!buffer || bytesLeidos == 0 || !sitioOut || maxSitio == 0 || !intervaloOut) {
        return 0;
    }

    std::string contenido(buffer, bytesLeidos);
    // Eliminar posible BOM UTF-8
    if (contenido.size() >= 3 &&
        static_cast<unsigned char>(contenido[0]) == 0xEF &&
        static_cast<unsigned char>(contenido[1]) == 0xBB &&
        static_cast<unsigned char>(contenido[2]) == 0xBF) {
        contenido.erase(0, 3);
    }

    bool enSeccionSensor = false;
    bool sitioEncontrado = false;
    bool intervaloEncontrado = false;
    std::string sitioValor;
    uint32_t intervaloValor = 2000;

    size_t pos = 0;
    while (pos <= contenido.size()) {
        size_t salto = contenido.find('\n', pos);
        std::string linea = (salto == std::string::npos)
            ? contenido.substr(pos)
            : contenido.substr(pos, salto - pos);
        pos = (salto == std::string::npos) ? contenido.size() + 1 : salto + 1;

        linea = Recortar(linea);
        if (linea.empty() || linea[0] == ';' || linea[0] == '#') {
            continue;
        }

        if (linea.front() == '[' && linea.back() == ']') {
            std::string sec = AMayusculas(Recortar(linea.substr(1, linea.size() - 2)));
            enSeccionSensor = (sec == "SENSOR");
            continue;
        }

        if (!enSeccionSensor) {
            continue;
        }

        size_t eq = linea.find('=');
        if (eq == std::string::npos) {
            continue;
        }

        std::string clave = AMayusculas(Recortar(linea.substr(0, eq)));
        std::string valor = Recortar(linea.substr(eq + 1));

        if (clave == "SITIO" && !valor.empty()) {
            sitioValor = valor;
            sitioEncontrado = true;
        } else if (clave == "INTERVALO_MS" && !valor.empty()) {
            char* endPtr = nullptr;
            unsigned long ms = std::strtoul(valor.c_str(), &endPtr, 10);
            if (endPtr != valor.c_str() && *endPtr == '\0' && ms > 0 && ms <= 600000UL) {
                intervaloValor = static_cast<uint32_t>(ms);
                intervaloEncontrado = true;
            }
        }
    }

    if (!sitioEncontrado || !intervaloEncontrado) {
        return 0;
    }

    std::strncpy(sitioOut, sitioValor.c_str(), maxSitio - 1);
    sitioOut[maxSitio - 1] = '\0';
    *intervaloOut = intervaloValor;
    return 1;
}

extern "C" int __cdecl ParsearLecturasCsv_C(
    const char* buffer,
    uint32_t bytesLeidos
) {
    g_lecturas.clear();
    if (!buffer || bytesLeidos == 0) {
        return 0;
    }

    std::string contenido(buffer, bytesLeidos);
    if (contenido.size() >= 3 &&
        static_cast<unsigned char>(contenido[0]) == 0xEF &&
        static_cast<unsigned char>(contenido[1]) == 0xBB &&
        static_cast<unsigned char>(contenido[2]) == 0xBF) {
        contenido.erase(0, 3);
    }

    bool encabezadoValido = false;
    size_t pos = 0;

    while (pos <= contenido.size()) {
        size_t salto = contenido.find('\n', pos);
        std::string linea = (salto == std::string::npos)
            ? contenido.substr(pos)
            : contenido.substr(pos, salto - pos);
        pos = (salto == std::string::npos) ? contenido.size() + 1 : salto + 1;

        linea = Recortar(linea);
        if (linea.empty()) {
            continue;
        }

        if (!encabezadoValido) {
            if (AMayusculas(linea) == "TEMPERATURA_C") {
                encabezadoValido = true;
                continue;
            } else {
                g_lecturas.clear();
                return 0;
            }
        }

        if (!EsTemperaturaValida(linea)) {
            g_lecturas.clear();
            return 0;
        }

        g_lecturas.push_back(linea);
    }

    return static_cast<int>(g_lecturas.size());
}

extern "C" int __cdecl ObtenerTotalLecturas_C(void) {
    return static_cast<int>(g_lecturas.size());
}

extern "C" int __cdecl ObtenerLecturaPorIndice_C(
    int indice,
    char* tempOut,
    uint32_t maxTemp
) {
    if (!tempOut || maxTemp == 0 || indice < 0 || static_cast<size_t>(indice) >= g_lecturas.size()) {
        return 0;
    }
    std::strncpy(tempOut, g_lecturas[indice].c_str(), maxTemp - 1);
    tempOut[maxTemp - 1] = '\0';
    return 1;
}

extern "C" void __cdecl FormatearLineaLectura_C(
    int numeroLectura,
    const char* tempStr,
    char* lineaOut,
    uint32_t maxLinea
) {
    if (!lineaOut || maxLinea == 0) return;
    const char* t = tempStr ? tempStr : "0.0";
    std::snprintf(lineaOut, maxLinea, "Lectura %d: %s C", numeroLectura, t);
    lineaOut[maxLinea - 1] = '\0';
}

extern "C" uint32_t __cdecl GenerarResultadosCsv_C(
    const char* sitio,
    char* outBuffer,
    uint32_t maxBuffer
) {
    if (!outBuffer || maxBuffer == 0 || g_lecturas.empty()) {
        return 0;
    }

    const char* nombreSitio = (sitio && sitio[0] != '\0') ? sitio : "Sitio";
    std::string salida = "sitio,numero,temperatura_c\r\n";

    for (size_t i = 0; i < g_lecturas.size(); ++i) {
        char fila[128];
        std::snprintf(
            fila,
            sizeof(fila),
            "%s,%zu,%s\r\n",
            nombreSitio,
            i + 1,
            g_lecturas[i].c_str()
        );
        salida += fila;
    }

    if (salida.size() >= maxBuffer) {
        return 0;
    }

    std::memcpy(outBuffer, salida.data(), salida.size());
    outBuffer[salida.size()] = '\0';
    return static_cast<uint32_t>(salida.size());
}

int main() {
    SetConsoleTitleA("Estacion de Monitoreo USB - Lenguajes de Interfaz (U4)");

    // Encabezado fijo de la estacion renderizado mediante rutina en Ensamblador
    ImprimirLineaConsolaASM(0, 15, "================================================================================");
    ImprimirLineaConsolaASM(1, 11, "  TECNOLOGICO NACIONAL DE MEXICO - CAMPUS CULIACAN | LENGUAJES DE INTERFAZ U4   ");
    ImprimirLineaConsolaASM(2, 7,  "  Estacion de Monitoreo Ambiental (Hibrido C++ / MASM x86) | Ctrl+C para salir  ");
    ImprimirLineaConsolaASM(3, 15, "================================================================================");
    ImprimirLineaConsolaASM(5, 8,  "Estado actual de la estacion:");

    // Transfiere el control al motor principal en Ensamblador MASM x86 (EstacionUSB.asm)
    EjecutarEstacionASM();
    return 0;
}
