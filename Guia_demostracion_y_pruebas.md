# Guia de Demostracion y Pruebas - Unidad 4

## Checklist previo a la demostracion

1. Tener el programa compilado en `Debug | x86` y la memoria USB **desconectada** antes de iniciar.
2. Verificar que en la raiz de la memoria USB esten `sensor.ini` y `lecturas.csv`.
3. Ejecutar el programa (`Ctrl + F5`): debe mostrar `Esperando memoria USB...` en gris claro sobre negro sin pedir ninguna tecla.

## Matriz de pruebas oficiales

| # | Prueba | Accion realizada | Resultado esperado en consola y USB |
|---|---|---|---|
| 1 | Conexion con archivos validos | Iniciar con USB desconectada e insertarla | Inicia automaticamente: `Esperando memoria USB...` (gris) -> `USB detectada: Tanque_A` (cian) -> `Leyendo archivo...` (blanco/azul) -> `Lectura 1..3` (verde claro) -> `Proceso terminado. Puede retirar la USB.` (verde claro). |
| 2 | Verificacion de resultados | Comparar `lecturas.csv`, consola y `resultados.csv` | Los 3 muestran `24.6`, `24.8`, `25.1` en el mismo orden; `resultados.csv` contiene `sitio,numero,temperatura_c` y filas numeradas desde 1. |
| 3 | Memoria conectada tras terminar | Dejar la USB conectada al finalizar | Mantiene `Proceso terminado. Puede retirar la USB.` en verde claro y ejecuta la sesion **una sola vez**. |
| 4 | Reconexion con lectura distinta | Retirar USB, editar un valor en `lecturas.csv` y reconectar | Al retirar vuelve a `Esperando memoria USB...`; al reconectar procesa el nuevo valor y sobrescribe `resultados.csv` sin recompilar. |
| 5 | Archivo de entrada faltante | Conectar USB con `sensor.ini` pero sin `lecturas.csv` | Muestra `Error al abrir lecturas.csv` en rojo claro sobre negro; mantiene el error hasta retirar la USB y luego vuelve a esperar. |
