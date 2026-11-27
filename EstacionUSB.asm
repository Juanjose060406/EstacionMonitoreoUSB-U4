TITLE Estacion de Monitoreo USB - Modulo Ensamblador MASM x86 (Irvine32)
; ============================================================================
; Tecnologico Nacional de Mexico - Campus Culiacan
; Asignatura: Lenguajes de Interfaz (SCC-1014) - Unidad 4
; Docente: Dr. Jose Luis Medina Jimenez
; Alumno: Angulo Martinez Juan Jose (24170471)
;
; Arquitectura Hibrida (MASM x86 32 bits + C++):
;   * MASM x86 controla el hardware/SO de bajo nivel:
;       - Deteccion de unidades fisicas USB con GetLogicalDrives y operaciones
;         de bits (NOT, AND, BT, SHL) sobre la mascara de 26 unidades (A:..Z:).
;       - Control de posicion fija de consola (Gotoxy), colores por estado
;         (SetTextColor) y limpieza completa de renglon (80 columnas).
;       - Operaciones de archivo Win32/Irvine32 (OpenInputFile, ReadFromFile,
;         CreateOutputFile, WriteToFile, CloseFile) con verificacion estricta
;         de handles y bytes transferidos.
;       - Temporizacion precisa entre lecturas con Delay.
;   * C++ (MainHibrido.cpp) provee analisis sintactico y formateo estructurado
;     invocado mediante convencion __cdecl (PROTO C).
; ============================================================================

INCLUDE Irvine32.inc

IFNDEF GetLogicalDrives
    GetLogicalDrives PROTO
ENDIF

; ---------------- Prototipos C++ externos (__cdecl) ----------------
ParsearSensorIni_C PROTO C,
    pBuffer:PTR BYTE,
    bytesLeidos:DWORD,
    pSitioOut:PTR BYTE,
    maxSitio:DWORD,
    pIntervaloOut:PTR DWORD

ParsearLecturasCsv_C PROTO C,
    pBuffer:PTR BYTE,
    bytesLeidos:DWORD

ObtenerTotalLecturas_C PROTO C

ObtenerLecturaPorIndice_C PROTO C,
    indice:DWORD,
    pTempOut:PTR BYTE,
    maxTemp:DWORD

FormatearLineaLectura_C PROTO C,
    numeroLectura:DWORD,
    pTempStr:PTR BYTE,
    pLineaOut:PTR BYTE,
    maxLinea:DWORD

GenerarResultadosCsv_C PROTO C,
    pSitio:PTR BYTE,
    pOutBuffer:PTR BYTE,
    maxBuffer:DWORD

; ---------------- Constantes del sistema ----------------
STATUS_ROW       = 6               ; Renglon fijo de estado en consola
LINE_WIDTH       = 80              ; Ancho fijo para limpiar caracteres residuales
POLL_DELAY_MS    = 350             ; Periodo de sondeo de unidades USB (ms)
STATE_PAUSE_MS   = 900             ; Pausa visual para estados intermedios (ms)

INI_BUF_MAX      = 2048
CSV_IN_BUF_MAX   = 16384
CSV_OUT_BUF_MAX  = 32768

; Atributos de color Irvine32 (foreground + background * 16)
COLOR_WAIT       = lightGray + (black * 16)    ; 07h: gris claro sobre negro
COLOR_DETECT     = cyan + (black * 16)         ; 03h: cian sobre negro
COLOR_READ       = white + (blue * 16)         ; 1Fh: blanco sobre azul
COLOR_ACTIVE     = lightGreen + (black * 16)   ; 0Ah: verde claro sobre negro
COLOR_ERROR      = lightRed + (black * 16)     ; 0Ch: rojo claro sobre negro
COLOR_DEFAULT    = lightGray + (black * 16)

.data
; ---------------- Rutas dinamicas en raiz de USB ----------------
pathIni          BYTE "X:\sensor.ini", 0
pathCsv          BYTE "X:\lecturas.csv", 0
pathOut          BYTE "X:\resultados.csv", 0

; ---------------- Mensajes de estado requeridos ----------------
msgWaiting       BYTE "Esperando memoria USB...", 0
prefixDetected   BYTE "USB detectada: ", 0
msgReading       BYTE "Leyendo archivo...", 0
msgFinished      BYTE "Proceso terminado. Puede retirar la USB.", 0
msgErrOpenCsv    BYTE "Error al abrir lecturas.csv", 0
msgErrWriteCsv   BYTE "Error al escribir resultados.csv", 0

; ---------------- Variables de control de dispositivo ----------------
prevDriveMask    DWORD 0
currDriveMask    DWORD 0
newDriveBits     DWORD 0
activeDriveBit   DWORD 0
activeDriveChar  BYTE  0

; ---------------- Configuracion de sesion y buffers ----------------
siteName         BYTE 64 DUP(0)
intervalMs       DWORD 2000
totalReadings    DWORD 0
currIndex        DWORD 0

fileHandle       DWORD 0
bytesTransferred DWORD 0
bytesToWrite     DWORD 0

iniBuffer        BYTE INI_BUF_MAX + 1 DUP(0)
csvInBuffer      BYTE CSV_IN_BUF_MAX + 1 DUP(0)
csvOutBuffer     BYTE CSV_OUT_BUF_MAX + 1 DUP(0)

tempValueBuf     BYTE 32 DUP(0)
statusLineBuf    BYTE 128 DUP(0)
paddedLineBuf    BYTE LINE_WIDTH + 1 DUP(0)

.code

; ============================================================================
; ImprimirLineaConsolaASM (exportada a C++ con convencion __cdecl)
; Posiciona el cursor con Gotoxy en (0, fila), establece el color con
; SetTextColor y escribe exactamente LINE_WIDTH (80) caracteres rellenando
; con espacios para borrar cualquier residuo de mensajes anteriores.
; ============================================================================
ImprimirLineaConsolaASM PROC C USES ebx ecx edx esi edi,
    fila:BYTE,
    colorAttr:DWORD,
    pTexto:PTR BYTE

    ; Preparar buffer de 80 espacios
    mov  edi, OFFSET paddedLineBuf
    mov  ecx, LINE_WIDTH
    mov  al, ' '
    cld
    rep  stosb
    mov  BYTE PTR [edi], 0

    ; Copiar texto hasta 00h o hasta completar 80 columnas
    mov  esi, pTexto
    test esi, esi
    jz   ilc_render
    mov  edi, OFFSET paddedLineBuf
    mov  ecx, LINE_WIDTH
ilc_copy:
    mov  al, [esi]
    test al, al
    jz   ilc_render
    mov  [edi], al
    inc  esi
    inc  edi
    loop ilc_copy

ilc_render:
    mov  dh, fila
    mov  dl, 0
    call Gotoxy

    mov  eax, colorAttr
    call SetTextColor

    mov  edx, OFFSET paddedLineBuf
    call WriteString

    ; Restaurar color por defecto tras escribir el bloque
    mov  eax, COLOR_DEFAULT
    call SetTextColor
    ret
ImprimirLineaConsolaASM ENDP

; ============================================================================
; ConstruirMensajeDetectada
; Concatena "USB detectada: " + siteName en statusLineBuf.
; ============================================================================
ConstruirMensajeDetectada PROC USES eax esi edi
    mov  esi, OFFSET prefixDetected
    mov  edi, OFFSET statusLineBuf
cmd_lp1:
    mov  al, [esi]
    test al, al
    jz   cmd_site
    mov  [edi], al
    inc  esi
    inc  edi
    jmp  cmd_lp1
cmd_site:
    mov  esi, OFFSET siteName
cmd_lp2:
    mov  al, [esi]
    test al, al
    jz   cmd_done
    mov  [edi], al
    inc  esi
    inc  edi
    jmp  cmd_lp2
cmd_done:
    mov  BYTE PTR [edi], 0
    ret
ConstruirMensajeDetectada ENDP

; ============================================================================
; EjecutarEstacionASM (exportada a C++ con convencion __cdecl)
; Ciclo principal de las 6 etapas de la estacion de monitoreo USB.
; ============================================================================
EjecutarEstacionASM PROC C USES ebx ecx edx esi edi
    ; Asegurar inicializacion interna de handles de consola de Irvine32
    call Initialize

    ; Capturar mascara inicial de unidades conectadas antes de entrar a espera
    call GetLogicalDrives
    mov  prevDriveMask, eax

; ----------------------------------------------------------------------------
; ETAPA 1: ESPERAR MEMORIA USB
; ----------------------------------------------------------------------------
StateWait:
    INVOKE ImprimirLineaConsolaASM, STATUS_ROW, COLOR_WAIT, ADDR msgWaiting

WaitLoop:
    mov  eax, POLL_DELAY_MS
    call Delay

    ; Consultar mapa de bits de unidades logicas (Bit 0=A: .. Bit 25=Z:)
    call GetLogicalDrives
    mov  currDriveMask, eax

    ; Operaciones de bits: detectar unidades que pasaron de 0 a 1
    ; newDriveBits = currDriveMask AND (NOT prevDriveMask)
    mov  ebx, prevDriveMask
    not  ebx
    and  eax, ebx
    mov  newDriveBits, eax

    ; Actualizar mascara previa (permite detectar futuras inserciones/retiros)
    mov  eax, currDriveMask
    mov  prevDriveMask, eax

    ; Si no aparecio ninguna unidad nueva, continuar esperando
    cmp  newDriveBits, 0
    je   WaitLoop

    ; ------------------------------------------------------------------------
    ; ETAPA 2: DETECTAR LA MEMORIA Y VERIFICAR PERFIL sensor.ini
    ; Recorrer bits 2 ('C:') hasta 25 ('Z:') de newDriveBits
    ; ------------------------------------------------------------------------
    mov  ecx, 2                     ; Empezar en C: (bit 2)
ScanDriveBits:
    cmp  ecx, 26
    jge  WaitLoop                   ; Ninguna unidad nueva tenia sensor.ini

    mov  eax, newDriveBits
    bt   eax, ecx                   ; CF = bit ECX de newDriveBits
    jnc  NextDriveBit

    ; Construir ruta "<LETRA>:\sensor.ini"
    mov  al, 'A'
    add  al, cl
    mov  activeDriveChar, al
    mov  activeDriveBit, ecx
    mov  pathIni[0], al

    ; Intentar abrir sensor.ini en la raiz de la unidad detectada
    push ecx                        ; Preservar indice de bit durante llamada Win32
    mov  edx, OFFSET pathIni
    call OpenInputFile
    pop  ecx

    cmp  eax, INVALID_HANDLE_VALUE
    je   NextDriveBit               ; La unidad carece de perfil sensor.ini

    ; Perfil encontrado: leer contenido de sensor.ini
    mov  fileHandle, eax
    mov  edx, OFFSET iniBuffer
    mov  ecx, INI_BUF_MAX
    call ReadFromFile
    jc   IniReadFailed
    mov  bytesTransferred, eax
    mov  BYTE PTR [iniBuffer + eax], 0

    mov  eax, fileHandle
    call CloseFile

    ; Validar y extraer SITIO e INTERVALO_MS mediante C++
    INVOKE ParsearSensorIni_C,
        ADDR iniBuffer,
        bytesTransferred,
        ADDR siteName,
        SIZEOF siteName,
        ADDR intervalMs

    cmp  eax, 0
    je   WaitLoop                   ; Perfil sensor.ini malformado, seguir esperando

    ; Mostrar "USB detectada: <SITIO>" en cian sobre negro
    call ConstruirMensajeDetectada
    INVOKE ImprimirLineaConsolaASM, STATUS_ROW, COLOR_DETECT, ADDR statusLineBuf
    mov  eax, STATE_PAUSE_MS
    call Delay
    jmp  StateOpenCsv

IniReadFailed:
    mov  eax, fileHandle
    call CloseFile
    jmp  WaitLoop

NextDriveBit:
    inc  ecx
    jmp  ScanDriveBits

; ----------------------------------------------------------------------------
; ETAPA 3: ABRIR Y LEER lecturas.csv
; ----------------------------------------------------------------------------
StateOpenCsv:
    INVOKE ImprimirLineaConsolaASM, STATUS_ROW, COLOR_READ, ADDR msgReading
    mov  eax, STATE_PAUSE_MS        ; Pausa visible para demostracion
    call Delay

    mov  al, activeDriveChar
    mov  pathCsv[0], al

    mov  edx, OFFSET pathCsv
    call OpenInputFile
    cmp  eax, INVALID_HANDLE_VALUE
    je   ErrorOpenCsv

    mov  fileHandle, eax
    mov  edx, OFFSET csvInBuffer
    mov  ecx, CSV_IN_BUF_MAX
    call ReadFromFile
    jc   ErrorReadCsv

    mov  bytesTransferred, eax
    mov  BYTE PTR [csvInBuffer + eax], 0

    mov  eax, fileHandle
    call CloseFile

    ; Procesar estrictamente los bytes leidos mediante C++
    INVOKE ParsearLecturasCsv_C, ADDR csvInBuffer, bytesTransferred
    cmp  eax, 0
    jle  ErrorOpenCsv

    mov  totalReadings, eax
    mov  currIndex, 0
    jmp  StateShowReadings

ErrorReadCsv:
    mov  eax, fileHandle
    call CloseFile

ErrorOpenCsv:
    INVOKE ImprimirLineaConsolaASM, STATUS_ROW, COLOR_ERROR, ADDR msgErrOpenCsv
    jmp  StateWaitRemoval

; ----------------------------------------------------------------------------
; ETAPA 4: MOSTRAR LAS LECTURAS EN POSICION FIJA DE CONSOLA
; ----------------------------------------------------------------------------
StateShowReadings:
    mov  eax, currIndex
    cmp  eax, totalReadings
    jge  StateSaveResults

    ; Obtener temperatura i-esima desde C++
    INVOKE ObtenerLecturaPorIndice_C, currIndex, ADDR tempValueBuf, SIZEOF tempValueBuf
    cmp  eax, 0
    je   StateSaveResults

    ; Formatear "Lectura N: XX.X C" (numeracion base 1)
    mov  ebx, currIndex
    inc  ebx
    INVOKE FormatearLineaLectura_C, ebx, ADDR tempValueBuf, ADDR statusLineBuf, SIZEOF statusLineBuf

    ; Actualizar el mismo renglon fijo en verde claro sobre negro
    INVOKE ImprimirLineaConsolaASM, STATUS_ROW, COLOR_ACTIVE, ADDR statusLineBuf

    ; Esperar el intervalo configurado en sensor.ini
    mov  eax, intervalMs
    call Delay

    inc  currIndex
    jmp  StateShowReadings

; ----------------------------------------------------------------------------
; ETAPA 5: GUARDAR resultados.csv Y FINALIZAR
; ----------------------------------------------------------------------------
StateSaveResults:
    INVOKE GenerarResultadosCsv_C, ADDR siteName, ADDR csvOutBuffer, CSV_OUT_BUF_MAX
    cmp  eax, 0
    je   ErrorWriteCsv
    mov  bytesToWrite, eax

    mov  al, activeDriveChar
    mov  pathOut[0], al

    mov  edx, OFFSET pathOut
    call CreateOutputFile
    cmp  eax, INVALID_HANDLE_VALUE
    je   ErrorWriteCsv

    mov  fileHandle, eax
    mov  edx, OFFSET csvOutBuffer
    mov  ecx, bytesToWrite
    call WriteToFile
    jc   ErrorWriteClose

    ; Comprobar que se escribieron exactamente todos los bytes previstos
    cmp  eax, bytesToWrite
    jne  ErrorWriteClose

    mov  eax, fileHandle
    call CloseFile

    ; Mostrar mensaje final en verde claro sobre negro
    INVOKE ImprimirLineaConsolaASM, STATUS_ROW, COLOR_ACTIVE, ADDR msgFinished
    jmp  StateWaitRemoval

ErrorWriteClose:
    mov  eax, fileHandle
    call CloseFile

ErrorWriteCsv:
    INVOKE ImprimirLineaConsolaASM, STATUS_ROW, COLOR_ERROR, ADDR msgErrWriteCsv
    jmp  StateWaitRemoval

; ----------------------------------------------------------------------------
; ETAPA 6: MANTENER ESTADO HASTA RETIRAR LA USB Y VOLVER A ESPERAR
; ----------------------------------------------------------------------------
StateWaitRemoval:
    mov  eax, POLL_DELAY_MS
    call Delay

    call GetLogicalDrives
    mov  currDriveMask, eax
    mov  prevDriveMask, eax

    ; Verificar si el bit de la unidad activa sigue presente
    mov  ecx, activeDriveBit
    bt   eax, ecx
    jc   StateWaitRemoval           ; Mientras siga conectada, mantener estado

    ; Unidad retirada: regresar a Etapa 1 listo para nueva conexion
    jmp  StateWait

    ret
EjecutarEstacionASM ENDP

END
