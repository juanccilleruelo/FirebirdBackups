# Plan de creación — Gestor de copias Firebird

## Objetivo del producto

Aplicación de escritorio Delphi, pequeña y monousuario, para configurar y operar copias Firebird de manera fiable. Orquesta las utilidades oficiales `gbak` y `nbackup`; no implementa formatos de backup ni pretende ser un administrador de bases de datos.

La primera versión gestionará varias bases `.fdb` o aliases, sus herramientas Firebird, destinos, programaciones, retención, historial, restauración guiada y verificación automática de restauración.

## Decisiones iniciales

| Área | Decisión para el MVP |
| --- | --- |
| Plataforma | Windows y Delphi VCL, con ejecución local como aplicación de bandeja/sesión de usuario. |
| Herramientas | Rutas configurables a `gbak.exe` y `nbackup.exe`, validadas al guardar. |
| Estrategias | `gbak` lógico; `nbackup` completo/incremental; política combinada. |
| Configuración e historial | Base local embebida y archivos de configuración sin secretos. |
| Secretos | Referencias a almacenamiento seguro de Windows; prohibido guardar o registrar contraseñas en texto claro. |
| Ejecución | Procesos hijos sin shell, con salida estándar/error capturada y saneada. |
| Restauración | Solo hacia una ruta nueva y vacía; nunca sobrescribir una base registrada. |
| Verificación | Restauración periódica aislada en carpeta temporal, comprobación de apertura y registro del resultado. |

Antes de fijar versiones y argumentos exactos, se comprobará la versión de Firebird soportada y la ayuda real de las utilidades instaladas. La documentación oficial de referencia para `nbackup` es [Firebird nbackup](https://firebirdsql.org/file/documentation/html/en/firebirddocs/nbackup/firebird-nbackup.html).

## Arquitectura propuesta

```text
VCL UI / icono de bandeja
        |
Casos de uso y políticas
        |-------------------- Scheduler
        |-------------------- Ejecutor de procesos (gbak / nbackup)
        |-------------------- Retención y manifiestos
        |-------------------- Verificación de restauración
        |-------------------- Alertas
        |
Repositorio de configuración e historial local
        |
Almacén de credenciales de Windows
```

Entidades principales:

- `DatabaseProfile`: nombre, `.fdb` o alias, modo de conexión, referencia de credencial y límites de alerta.
- `Toolchain`: instalación Firebird y rutas verificadas a las utilidades.
- `BackupPolicy`: método, calendario, destino, retención y política de prueba.
- `BackupRun`: instantánea inmutable de ejecución, duración, tamaño, resultado, salida saneada y artefactos generados.
- `BackupArtifact`: fichero, método, nivel, fecha, relación de cadena y estado de verificación.

## Fases de entrega

### 0. Descubrimiento y contrato técnico

- Definir versiones Firebird soportadas y compatibilidad Windows/Delphi.
- Inspeccionar `gbak --help` y `nbackup --help` de una instalación objetivo; documentar argumentos y códigos de salida que se soportarán.
- Elegir la biblioteca de almacenamiento local y el mecanismo de Credential Manager de Windows.
- Acordar límites operativos: volumen típico, ventanas de copia, permisos de red, retención y canal de avisos.
- Crear una matriz de pruebas usando bases de ejemplo desechables.

Criterio de salida: contrato de herramientas, modelo de configuración y casos de prueba de seguridad aprobados.

### 1. Esqueleto Delphi y dominio

- Crear proyecto VCL y unidades separadas para dominio, persistencia, procesos, scheduler y UI.
- Implementar alta/edición de perfiles de base, toolchains y destinos.
- Validar extensiones/aliases, directorios, escritura, espacio libre y presencia/versión de las herramientas.
- Implementar almacenamiento de secretos mediante referencias, sin texto plano.
- Añadir pruebas unitarias de validación y serialización sin secretos.

Criterio de salida: se pueden guardar perfiles válidos y rechazar configuraciones peligrosas o incompletas.

### 2. Ejecución manual segura

- Implementar lanzador de procesos sin shell que capture stdout/stderr, timeout y cancelación.
- Construir argumentos desde objetos tipados y ocultar credenciales en todas las trazas.
- Implementar `gbak` lógico y `nbackup` completo; añadir incrementales tras validar las reglas de cadena.
- Guardar el historial de ejecuciones con inicio, fin, duración, salida, tamaño, código de salida y diagnóstico.
- Bloquear ejecuciones concurrentes sobre la misma base.

Criterio de salida: una copia manual deja una evidencia completa y sana; un fallo no se confunde con éxito.

### 3. Políticas, programación y retención

- Implementar programación diaria/semanal/mensual y estado visible de próxima/última ejecución.
- Añadir políticas combinadas, por ejemplo `nbackup` diario más `gbak` semanal.
- Implementar retención por antigüedad y número de copias.
- Hacer la limpieza consciente de cadenas `nbackup`: no borrar bases de incrementales todavía retenidos.
- Mostrar vista previa y resultado de la limpieza.

Criterio de salida: la aplicación puede operar de forma autónoma sin romper una cadena incremental.

### 4. Restauración guiada y prueba periódica

- Crear asistente de restauración que exija una carpeta nueva/vacía, muestre el origen y pida confirmación final.
- Implementar restauración de prueba en una ubicación temporal única y no productiva.
- Comprobar que la base restaurada puede abrirse mediante una comprobación mínima definida en la fase 0.
- Registrar evidencia de prueba y limpiar exclusivamente la carpeta temporal que creó la propia ejecución.

Criterio de salida: una copia se considera verificada solo tras una restauración de prueba correcta.

### 5. Alertas y endurecimiento operativo

- Alertar por falta de espacio, destino inaccesible, copia fallida, timeout, antigüedad excesiva y verificación fallida.
- Añadir guía de recuperación para ejecuciones interrumpidas y estados de bloqueo de `nbackup`.
- Probar red, carpeta sincronizada, cancelación, reinicio de la aplicación y errores de permisos.
- Revisar protección de secretos, borrado seguro de temporales y legibilidad de los informes.

Criterio de salida: escenarios de fallo comunes son detectables, explicables y recuperables.

## Invariantes de seguridad

- No copiar una `.fdb` activa con un copiado de archivos normal. El único flujo de copia externa permitido se modela explícitamente con `nbackup -LOCK` y `-UNLOCK`, incluida su recuperación tras error.
- Nunca registrar contraseñas, cadenas de conexión completas con secreto ni argumentos sin sanear.
- Nunca restaurar encima de una ruta de producción o una base registrada.
- No eliminar artefactos de una cadena incremental que aún tenga dependientes retenidos.
- No marcar una ejecución como correcta por existir un archivo: deben ser correctos el proceso, su código de salida, el artefacto y las comprobaciones aplicables.

## Riesgos que se resolverán antes de producción

- Diferencias de sintaxis y compatibilidad entre versiones de Firebird.
- Permisos de cuentas de usuario/servicio sobre bases, red y destinos sincronizados.
- Tamaño de archivos, espacio temporal y tiempo máximo realista de copia/restauración.
- Reglas concretas de recuperación después de cortes durante `nbackup`.
- Mecanismo de ejecución cuando nadie tenga abierta la sesión de Windows; si se necesita servicio o Programador de tareas, se diseña explícitamente en una fase posterior.

## Definición de listo para la primera versión

- Configura al menos dos bases y dos destinos de tipos distintos.
- Ejecuta y conserva `gbak`, `nbackup` completo e incremental con historial verificable.
- Programa una política diaria y una mensual/semana combinada.
- Aplica retención sin romper cadenas de incrementales.
- Restaura guiado hacia una ruta nueva y ejecuta una restauración de prueba automatizada.
- Muestra alertas operativas y nunca expone credenciales en UI, logs o configuración.
