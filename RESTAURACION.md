# Restauración y verificación

Este documento describe cómo se generan bases de datos a partir de las copias
físicas (`nbackup`) y cómo se comprueba automáticamente que la última cadena
conservada se puede restaurar y consultar.

## Restauración manual

Las opciones están en el menú contextual de cada copia:

- **Generar base de datos a partir de esta copia** para una copia completa.
- **Generar base de datos hasta este punto** para una copia incremental.

Antes de pedir la carpeta de destino se muestra un mensaje que explica:

- que se creará una base de datos nueva;
- que la base de datos original no se abrirá ni se modificará;
- que las copias tampoco se modificarán;
- que la base generada representa el estado de la copia y no incluye cambios
  posteriores.

La carpeta de destino propuesta por defecto es la carpeta de las copias de esa
base de datos, pero puede cambiarse en el selector. La base generada no se
registra en el árbol y no se sobrescribe ningún archivo existente.

Antes de ejecutar `nbackup` se comprueba que la carpeta sea accesible, admita
escritura y tenga espacio libre para la cadena. El requisito se estima sumando
los archivos `.nbk`, con un margen del 10 % y un mínimo de 1 MB. Si la
comprobación falla, la restauración no se inicia y se registra un error.

### Cadena restaurada

- Copia completa: se restaura únicamente su archivo `.nbk`.
- Copia incremental: se restauran la copia completa base y esa incremental.

Las incrementales actuales se generan con `nbackup` en nivel 1 respecto a la
completa. Por tanto, una incremental contiene los cambios acumulados desde la
completa; no se incluyen las incrementales posteriores. La restauración la
valida el propio `nbackup` mediante la cadena de identificadores de los
archivos.

### Nombre del archivo generado

```text
<nombre>_DB<id>_RESTORE_F<completa>[_I<incremental>]_AAAAMMDD_HHNNSS.fdb
```

Ejemplos:

```text
TGHOTEL_DB2_RESTORE_F101_20261218_155625.fdb
TGHOTEL_DB2_RESTORE_F101_I102_20261218_155435.fdb
```

Si el nombre ya existe se añade un sufijo `_2`, `_3`, etc. El nombre incluye los
identificadores de las ejecuciones para poder relacionar el resultado con el
historial de FirebirdBackups.

### Registro

La operación manual se registra con la categoría **Restauración**:

- mensaje con el resultado;
- ruta del archivo generado;
- archivos de copia utilizados;
- diagnóstico del proceso si falla.

La restauración manual no ejecuta la comprobación funcional automática que se
describe a continuación; la comprobación periódica se realiza siempre sobre la
última cadena activa.

## Verificación automática

### Frecuencia

Cada base de datos registrada se verifica cada **7 días** mientras la aplicación
está abierta. La fecha de referencia es el último intento de verificación
registrado en la actividad (correcto o con aviso/error). Si no existe ninguno, el
primer intento se realiza en el siguiente ciclo del temporizador interno, unos
30 segundos después de abrir la aplicación.

El intervalo está fijado por la constante `CVerificationIntervalDays` de
`Source/Backup/BackupRestore.pas`. No se ha añadido todavía un campo en la
interfaz para cambiarlo.

### Cadena verificada

Se toma la última ejecución correcta **activa** de esa base de datos:

- si es una copia completa, se restaura solo esa copia;
- si es una incremental, se restaura su copia completa base y esa incremental.

No se verifican todas las cadenas históricas: solo la última. Las copias
retiradas no se eligen como punto de partida.

### Proceso

1. Se crea una carpeta temporal única:
   `FirebirdBackupsVerify_DB<id>_AAAAMMDD_HHNNSS_mmm`.
   Por defecto se usa la carpeta temporal de usuario de Windows; si no se puede
   crear allí, se intenta en la carpeta de la aplicación.
2. Se comprueba que la carpeta es accesible, admita escritura y tenga espacio
   libre para la cadena. El requisito se estima sumando los archivos `.nbk`,
   con un margen del 10 % y un mínimo de 1 MB.
3. Se ejecuta `nbackup -R` en esa carpeta con los archivos de la cadena elegida.
4. Se comprueba que el proceso termina con código 0 y que la base `.fdb` existe.
5. Se abre la base restaurada con `isql` usando las credenciales guardadas de la
   base original.
6. Se ejecuta una comprobación funcional sobre todas las tablas de usuario
   (`RDB$SYSTEM_FLAG = 0` y `RDB$RELATION_TYPE = 0`). Para cada tabla se intenta
   leer la primera fila; una tabla vacía también debe poder consultarse sin
   error. No se usan recuentos de registros ni se muestran datos de usuario.
7. Se elimina únicamente la carpeta temporal creada por la verificación.

Si cualquiera de los pasos falla, la verificación se marca como fallida y se
conserva el detalle en la actividad. La base de datos original no se abre ni se
modifica durante este proceso.

### Por qué no se inserta un registro de prueba

Se consideró crear un registro comprobatorio en la base original. No se ha hecho
en esta versión porque:

- una copia existente puede ser anterior a la creación del registro, por lo que
  su ausencia en la base restaurada sería normal y no demostraría un fallo;
- insertar datos o crear tablas en producción modifica la base original;
- la comprobación funcional de lectura de todas las tablas ya permite detectar
  una restauración que no se puede utilizar.

La base restaurada es una instantánea histórica. Por eso la verificación no
compara sus datos con los de la base actual; comprueba que la cadena se restaura
y que el contenido restaurado se puede consultar.

### Precondiciones

La verificación automática necesita:

- el servidor Firebird en ejecución;
- credenciales guardadas para la base de datos;
- `nbackup.exe` e `isql.exe` localizables en la instalación de Firebird;
- que la última ejecución correcta activa y sus archivos `.nbk` sigan
  disponibles;
- que haya espacio libre suficiente en la carpeta temporal elegida.

Si faltan el servidor, las credenciales, las herramientas o la cadena se
registra un aviso con categoría **Verificación** y se volverá a intentar en el
siguiente intervalo. Si no hay espacio o falla la restauración o la comprobación
funcional, se registra un error.

### Cómo revisar los resultados

En la ventana principal, al seleccionar una base de datos en el árbol se muestra
su actividad. Las entradas de verificación tienen la categoría **Verificación**.
El detalle indica:

- las fechas de la copia completa y, si aplica, de la incremental;
- los archivos de copia utilizados;
- si la restauración y la comprobación funcional fueron correctas;
- los errores o diagnósticos si fallaron;
- si la carpeta temporal se eliminó correctamente.

El mensaje **Backups > Ver registro...** permite revisar el registro global de
todas las bases.

### Limitaciones conocidas

- El intervalo está fijado en 7 días y no es configurable desde la interfaz.
- Los timeouts están fijados en 2 horas para `nbackup` y 5 minutos para `isql`.
  Al agotarse, el proceso se termina automáticamente y se registra un error.
- Solo se verifica la última cadena activa de cada base de datos.
- La comprobación no compara datos con la base original ni inserta marcas de
  prueba.
- La verificación requiere que la aplicación esté abierta y que el servidor
  Firebird funcione. No sustituye a una política de pruebas de restauración
  independiente.
- La restauración no comienza si no hay espacio suficiente. No se intenta
  liberar espacio automáticamente.
- No se intenta recuperar ni desbloquear una restauración interrumpida o un
  bloqueo de `nbackup`. El error se registra en la actividad.
- No se detectan de forma específica carpetas sincronizadas o cuotas de nube.
  Solo se comprueba el acceso, la escritura y el espacio que informa el sistema
  de archivos.
