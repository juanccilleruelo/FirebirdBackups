# Restauración y verificación

Este documento describe cómo se generan bases de datos a partir de las copias
físicas (`nbackup`) y lógicas (`gbak`) y cómo se comprueba automáticamente que
la última cadena física y la última copia lógica conservadas se pueden restaurar
y consultar.

## Restauración manual

Las opciones están en el menú contextual de cada copia:

- **Generar base de datos a partir de esta copia** para una copia completa.
- **Generar base de datos hasta este punto** para una copia incremental.
- **Generar base de datos a partir de esta copia lógica** para una copia `gbak`.

Antes de pedir la carpeta de destino se muestra un mensaje que explica:

- que se creará una base de datos nueva;
- que la base de datos original no se abrirá ni se modificará;
- que las copias tampoco se modificarán;
- que la base generada representa el estado de la copia y no incluye cambios
  posteriores.

La carpeta de destino propuesta por defecto es la carpeta de las copias de esa
base de datos, pero puede cambiarse en el selector. La base generada no se
registra en el árbol y no se sobrescribe ningún archivo existente.

Durante la generación se muestra una barra de progreso estimada en la ventana
principal, con la etiqueta del método y de la base. La barra no es un porcentaje
real de `nbackup` o `gbak`; utiliza el tamaño de la base o de las copias y el
tiempo transcurrido, como en las copias programadas.

Antes de ejecutar la restauración se comprueba que la carpeta sea accesible,
admita escritura y tenga espacio libre. En las copias físicas el requisito se
estima sumando los archivos `.nbk`; en las copias lógicas se usa el tamaño de la
base de origen guardado al crear la copia. En ambos casos se añade un margen del
10 % y un mínimo de 1 MB. Si la comprobación falla, la restauración no se inicia
y se registra un error.

### Cadena restaurada

- Copia completa: se restaura únicamente su archivo `.nbk`.
- Copia incremental: se restauran la copia completa base y esa incremental.
- Copia lógica: se restaura únicamente su archivo `.fbk`; no depende de ninguna
  otra copia.

Las incrementales actuales se generan con `nbackup` en nivel 1 respecto a la
completa. Por tanto, una incremental contiene los cambios acumulados desde la
completa; no se incluyen las incrementales posteriores. La restauración la
valida el propio `nbackup` mediante la cadena de identificadores de los
archivos.

### Nombre del archivo generado

```text
<nombre>_DB<id>_RESTORE_F<completa>[_I<incremental>]_AAAAMMDD_HHNNSS.fdb
<nombre>_DB<id>_RESTORE_L<runId>_AAAAMMDD_HHNNSS.fdb
```

Ejemplos:

```text
TGHOTEL_DB2_RESTORE_F101_20261218_155625.fdb
TGHOTEL_DB2_RESTORE_F101_I102_20261218_155435.fdb
TGHOTEL_DB2_RESTORE_L47_20261220_041500.fdb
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
última cadena física activa y la última copia lógica activa.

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

### Copia o cadena verificada

Se toman, por separado, la última ejecución física correcta **activa** y la
última copia lógica correcta **activa** de esa base de datos:

- Para la copia física, si es completa se restaura solo esa copia; si es una
  incremental, se restaura su copia completa base y esa incremental.
- Para la copia lógica, se restaura únicamente su archivo `.fbk`.

Cada método genera su propia entrada de verificación. No se verifican todas las
cadenas o copias históricas: solo la última de cada tipo. Las copias retiradas no
se eligen como punto de partida.

### Proceso

1. Por cada método que se vaya a verificar se crea una carpeta temporal única:
   `FirebirdBackupsVerify_DB<id>_AAAAMMDD_HHNNSS_mmm`.
   Por defecto se usa la carpeta temporal de usuario de Windows; si no se puede
   crear allí, se intenta en la carpeta de la aplicación.
2. Se comprueba que la carpeta es accesible, admita escritura y tenga espacio
   libre. Para la copia física se suman los archivos `.nbk`; para la lógica se
   usa el tamaño de la base de origen guardado al crear la copia. En ambos casos
   se aplica un margen del 10 % y un mínimo de 1 MB.
3. Se ejecuta `nbackup -R` o `gbak -c` en esa carpeta, según el método.
4. Se comprueba que el proceso termina con código 0 y que la base `.fdb` existe.
5. Se abre la base restaurada con `isql` usando las credenciales guardadas de la
   base original.
6. Se ejecuta una comprobación funcional sobre todas las tablas de usuario
   (`RDB$SYSTEM_FLAG = 0` y `RDB$RELATION_TYPE = 0`). Para cada tabla se intenta
   leer la primera fila; una tabla vacía también debe poder consultarse sin
   error. No se usan recuentos de registros ni se muestran datos de usuario.
7. Se elimina únicamente la carpeta temporal creada para esa verificación.

Si cualquiera de los pasos falla, esa verificación se marca como fallida y se
conserva el detalle en la actividad; el otro método se verifica igualmente. La
base de datos original no se abre ni se modifica durante este proceso.

Durante la restauración de verificación, la ventana principal muestra la misma
barra de progreso estimada que durante una generación manual.

### Por qué no se inserta un registro de prueba

Se consideró crear un registro comprobatorio en la base original. No se ha hecho
en esta versión porque:

- una copia existente puede ser anterior a la creación del registro, por lo que
  su ausencia en la base restaurada sería normal y no demostraría un fallo;
- insertar datos o crear tablas en producción modifica la base original;
- la comprobación funcional de lectura de todas las tablas ya permite detectar
  una restauración que no se puede utilizar.

La base restaurada es una instantánea histórica. Por eso la verificación no
compara sus datos con los de la base actual; comprueba que la cadena o copia se
restaura y que el contenido restaurado se puede consultar.

### Precondiciones

La verificación automática necesita:

- el servidor Firebird en ejecución;
- credenciales guardadas para la base de datos;
- `isql.exe` localizable en la instalación de Firebird;
- `nbackup.exe` para verificar la copia física y `gbak.exe` para verificar la
  copia lógica;
- que la última ejecución física activa y sus archivos `.nbk`, o la última copia
  lógica activa y su archivo `.fbk`, sigan disponibles;
- que haya espacio libre suficiente en la carpeta temporal elegida.

Si faltan el servidor, las credenciales, `isql` o una de las copias se registra
un aviso con categoría **Verificación**. Si falta `nbackup` o `gbak`, se registra
un aviso y se verifica el método cuya herramienta esté disponible. Si no hay
espacio o falla la restauración o la comprobación funcional, se registra un
error.

### Cómo revisar los resultados

En la ventana principal, al seleccionar una base de datos en el árbol se muestra
su actividad. Las entradas de verificación tienen la categoría **Verificación**.
El detalle indica:

- el método verificado (física o lógica);
- las fechas de la copia completa y, si aplica, de la incremental;
- la fecha de la copia lógica, si se verifica una copia lógica;
- los archivos de copia utilizados;
- si la restauración y la comprobación funcional fueron correctas;
- los errores o diagnósticos si fallaron;
- si la carpeta temporal se eliminó correctamente.

El mensaje **Backups > Ver registro...** permite revisar el registro global de
todas las bases.

### Limitaciones conocidas

- El intervalo está fijado en 7 días y no es configurable desde la interfaz.
- Los timeouts están fijados en 2 horas para `nbackup` y `gbak`, y 5 minutos para
  `isql`. Al agotarse, el proceso se termina automáticamente y se registra un
  error.
- Solo se verifica la última cadena física activa y la última copia lógica
  activa de cada base de datos.
- La comprobación no compara datos con la base original ni inserta marcas de
  prueba.
- La verificación requiere que la aplicación esté abierta y que el servidor
  Firebird funcione. No sustituye a una política de pruebas de restauración
  independiente.
- La restauración no comienza si no hay espacio suficiente. No se intenta
  liberar espacio automáticamente.
- No se intenta recuperar ni desbloquear una restauración interrumpida o un
  bloqueo de `nbackup` o `gbak`. El error se registra en la actividad.
- No se detectan de forma específica carpetas sincronizadas o cuotas de nube.
  Solo se comprueba el acceso, la escritura y el espacio que informa el sistema
  de archivos.
