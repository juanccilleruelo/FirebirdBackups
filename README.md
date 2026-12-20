# FirebirdBackups

Gestor de copias de seguridad Firebird para Windows, desarrollado en Delphi. Está pensado para el cliente o administrador que necesita una operación sencilla y fiable, no un administrador completo de bases de datos.

La aplicación orquesta las utilidades oficiales de Firebird (`gbak`, `nbackup` e `isql`): configura las bases, ejecuta las copias, conserva los artefactos necesarios, registra evidencias, avisa de fallos y comprueba periódicamente que una copia se puede restaurar.

## Estado

Proyecto en desarrollo activo. La versión actual registra bases, configura y
ejecuta copias físicas con `nbackup` y copias lógicas con `gbak` (manuales y
programadas), aplica retención por método, genera bases de datos restauradas y
realiza una verificación funcional periódica de la última cadena física y de la
última copia lógica. Antes de copiar o restaurar comprueba el destino y el
espacio libre, y aplica timeouts a `nbackup`, `gbak` e `isql`.

El plan inicial está disponible en [PLAN.md](PLAN.md) y las reglas de trabajo específicas del producto en [`.agents/skills/firebird-backup-manager/SKILL.md`](.agents/skills/firebird-backup-manager/SKILL.md).

## Idioma de la interfaz

La aplicación detecta al iniciar el idioma de la interfaz de usuario de Windows. Si el idioma principal es español, cualquiera de sus variantes, los formularios, las notificaciones y los mensajes se muestran en español. En cualquier otro caso se muestran en inglés. Los textos base del código y de la interfaz están en inglés. Los mensajes del registro de actividad guardados con versiones anteriores en español también se traducen al inglés cuando el idioma activo es inglés.

## Alcance del MVP

- Registrar varias bases Firebird mediante ruta `.fdb` o alias, junto con sus credenciales seguras.
- Registrar y validar las rutas físicas a `gbak.exe`, `nbackup.exe` e `isql.exe`, con detección automática y posibilidad de indicar rutas propias.
- Ejecutar copias lógicas con `gbak`, copias físicas completas/incrementales con `nbackup` y políticas combinadas.
- Programar copias y aplicar retención, respetando las dependencias de las cadenas incrementales.
- Usar destinos locales, compartidos de red o carpetas sincronizadas.
- Conservar el historial reciente de cada ejecución: fechas, duración, tamaño, resultado y diagnóstico saneado.
- Restaurar manualmente una copia completa, incremental o lógica en una carpeta
  elegida, generando siempre un archivo nuevo.
- Restaurar periódicamente en un entorno temporal y validar que la copia es utilizable.
- Alertar por espacio insuficiente, fallo, timeout, destino no accesible o antigüedad excesiva de la última copia correcta.

## Principios de seguridad

- No se implementa un formato propio de respaldo: se invocan las herramientas oficiales de Firebird.
- No se copia una `.fdb` activa con operaciones normales de archivos. Cualquier copia externa debe modelarse con el flujo seguro `nbackup -LOCK` / `-UNLOCK`.
- Las restauraciones nunca sobrescriben una base de producción ni una base registrada.
- Las contraseñas no se guardan en texto plano ni aparecen en argumentos registrados, mensajes de error o logs.
- Un archivo creado no equivale a una copia válida: el resultado debe considerar el código de salida, el artefacto generado y, cuando aplique, su restauración de prueba.
- La retención nunca puede eliminar una base de una cadena `nbackup` que aún tenga incrementales conservados.

## Estrategia recomendada

| Necesidad | Herramienta | Uso previsto |
| --- | --- | --- |
| Copias frecuentes y rápidas de bases grandes | `nbackup` | Completas e incrementales programadas. |
| Respaldo lógico y comprobación de consistencia operativa | `gbak` | Copia semanal o mensual y restauraciones de prueba. |
| Mayor cobertura | Ambas | `nbackup` diario más `gbak` periódico y prueba de restauración. |

## Nombres de los ficheros de copia

Las copias físicas generadas por `nbackup` se nombran así:

```text
AAAAMMDD_HHNNSS_mmm_DB<id>_<nombre>_<FULL|INC>.nbk
```

Por ejemplo:

```text
20261218_020000_123_DB01_TGHOTEL_FULL.nbk
20261219_021500_456_DB01_TGHOTEL_INC.nbk
```

La fecha y la hora van al principio para que el orden alfabético coincida con
el orden cronológico. El nombre de la base se sanea y el identificador
`DB<id>` evita ambigüedades. Si coincide un nombre, se añade un sufijo `_2`,
`_3`, etc. La relación de cada incremental con su copia completa se guarda en
el historial de ejecuciones, no se deduce del nombre del fichero.

Si se desea priorizar el orden por nombre de base de datos, la forma recomendada
es configurar un directorio de destino diferente para cada base.

Las copias lógicas generadas por `gbak` se nombran así:

```text
AAAAMMDD_HHNNSS_mmm_DB<id>_<nombre>_LOGICAL.fbk
```

Por ejemplo:

```text
20261220_040000_123_DB01_TGHOTEL_LOGICAL.fbk
```

Las bases generadas manualmente se nombran así:

```text
<nombre>_DB<id>_RESTORE_F<completa>[_I<incremental>]_AAAAMMDD_HHNNSS.fdb
```

Para una copia lógica:

```text
<nombre>_DB<id>_RESTORE_L<runId>_AAAAMMDD_HHNNSS.fdb
```

Si el nombre ya existe se añade un sufijo `_2`, `_3`, etc.

## Agenda y copias programadas

Cada base dispone de dos configuraciones independientes:

- **Agenda física** (menú contextual de la base, **Editar programación**):
  casilla **Agenda física activa**, copia completa semanal con día y hora,
  copia incremental diaria opcional, directorio de destino y número de cadenas
  completas a conservar.
- **Copias lógicas** (menú contextual de la base, **Configurar copias
  lógicas...**): ventana propia con activación independiente, frecuencia semanal
  o mensual, destino propio, retención de copias lógicas y botón **Ejecutar
  ahora**.

En el árbol de bases, el nodo de la base muestra dos indicadores:

- Un tick verde o un aspa gris para la agenda física.
- Un círculo gris si las copias lógicas están desactivadas y verde si están
  activadas.

Los nodos de copia no muestran tick ni círculo; solo el nodo de la base refleja
el estado de las agendas.

Cada copia correcta se añade como nodo hijo de su base de datos, con su tipo y
fecha. Las copias físicas completas muestran debajo sus incrementales. Las
copias lógicas son nodos independientes con el texto **«Lógica - fecha»** y no
tienen hijos. Las copias retiradas por la retención permanecen en el árbol con
la marca **«retirada»**; las copias fallidas no se añaden.

La casilla **Mostrar retiradas** de la barra del árbol, activada por defecto,
muestra u oculta los nodos retirados. Con clic derecho sobre una copia se abre
un menú contextual propio con la opción **Eliminar** al final. Al eliminar se
borran definitivamente del disco los archivos `.nbk` o `.fbk`; de esas copias
solo queda constancia en el historial, marcadas como retiradas. Si se elimina
una copia completa física se eliminan también todas sus copias incrementales.
La operación queda registrada en la actividad.

El planificador puede ejecutarse de dos formas:

- **Como servicio de Windows** (modo desactivado por defecto). La agenda y la
  verificación siguen funcionando aunque se cierre la interfaz. Si se activa el
  modo de servicio y el servicio no está instalado, se solicita elevación de
  permisos para instalarlo e iniciarlo. Si se cancela la elevación o falla la
  instalación, la casilla queda desactivada y FirebirdBackups continúa en modo
  aplicación.
- **Como aplicación**. La agenda funciona mientras la interfaz está abierta. Al
  cerrarla se detiene la programación local.

Al actualizar desde una versión anterior, si la configuración tenía el modo de
servicio activado, se desactiva automáticamente una vez en el primer arranque.
Después se puede volver a activar desde el diálogo de configuración.

El servicio se llama `FirebirdBackupsService`, se inicia automáticamente y se
ejecuta con la cuenta `LocalSystem`. Por eso los destinos de red deben ser
accesibles para la cuenta del equipo; las unidades de red asignadas por el
usuario no están disponibles. La autenticación de Firebird por Windows usa la
identidad del servicio, no la del usuario interactivo. Las credenciales de
Firebird se copian a un almacén auxiliar cifrado con DPAPI de máquina y con
permisos restringidos,
situado junto al ejecutable, para que el servicio pueda usarlas. Esa copia se
actualiza al activar el servicio y al guardar o borrar credenciales.

Si ya hay un servicio en ejecución, la interfaz lo detecta y no crea otro
planificador local. Solo se permite una instancia de la interfaz por sesión de
Windows; volver a abrirla trae al frente la existente. Las notificaciones
emergentes se muestran únicamente mientras la interfaz está abierta; el servicio
deja constancia de su actividad en el registro.

Las operaciones manuales de la interfaz y las programadas por el servicio
comparten un bloqueo por base de datos para impedir copias o restauraciones
simultáneas sobre la misma base. Los cambios de retención que borran copias y
las eliminaciones se rechazan mientras exista una operación activa.

El modo servicio se controla desde **Configuración > Servicio de Windows...**.
El cambio requiere permisos de administrador. Al desactivarlo se detiene y
desinstala el servicio.

El servicio deja de aceptar trabajos nuevos cuando se pide su detención, pero no
interrumpe una copia o verificación en curso. La desinstalación espera hasta dos
minutos a que termine; si la operación continúa, se informa del error. Si se
actualiza el ejecutable con el servicio en ejecución, hay que reiniciar el
servicio para cargar la versión nueva.

Si ni el servicio ni la aplicación estaban en ejecución cuando llegó una hora
programada, la ejecución se registra como perdida y no se recupera
automáticamente. Si la copia completa y la incremental coinciden en la misma
franja horaria, se ejecuta la completa y se omite la incremental de esa franja.

Los botones **Ejecutar ahora** realizan la copia inmediatamente, aunque la
agenda correspondiente esté desactivada. La incremental exige una copia
completa previa dentro del directorio de destino.

## Copias lógicas con `gbak`

Las copias lógicas se configuran en la ventana independiente **Configuración de
copias lógicas**, accesible desde el menú contextual de la base. Allí se
configuran:

- **Copias lógicas activadas**: interruptor propio, independiente de la agenda
  física.
- Frecuencia **Semanal** o **Mensual**. En la modalidad mensual se elige un día
  del mes; si ese día no existe, se ejecuta el último día del mes.
- Día y hora.
- Directorio de destino propio.
- Número de copias lógicas a conservar.
- Botón **Ejecutar ahora**.

`gbak` no hace copias incrementales: cada ejecución genera una copia lógica
completa e independiente. No hay cadena de dependencias. La retención conserva
las N copias lógicas más recientes y no toca las cadenas de `nbackup`.

Las ejecuciones de `gbak` se registran en la actividad con la categoría **Copia
lógica**; los avisos de agenda se mantienen en **Agenda**. La restauración
manual de una copia lógica usa `gbak -c`, crea una base nueva y se registra en
**Restauración**.

## Restauración manual

Con clic derecho sobre una copia se puede elegir:

- **Generar base de datos a partir de esta copia** para una copia completa.
- **Generar base de datos hasta este punto** para una copia incremental.
- **Generar base de datos a partir de esta copia lógica** para una copia `gbak`.

El mensaje de confirmación indica que la base de datos original no se abrirá ni
se modificará y que las copias tampoco se modificarán. A continuación se pide
una carpeta de destino, que por defecto es la carpeta donde están las copias de
esa base de datos. La operación crea un archivo `.fdb` nuevo en esa carpeta; no
registra la base generada en el árbol ni sobrescribe archivos existentes.

La restauración usa `nbackup -R`:

- Una copia completa se restaura directamente desde su archivo `.nbk`.
- Una copia incremental restaura la copia completa base y esa incremental. Al
  ser las incrementales actuales de nivel 1 respecto a la completa, no se
  incluyen las incrementales posteriores.

Una copia lógica se restaura con `gbak -c` y no necesita ninguna otra copia.
La restauración manual no ejecuta la comprobación funcional automática; esa
comprobación forma parte del proceso periódico de verificación.

La base generada refleja los datos en la fecha de la copia, no los cambios
posteriores. La operación queda en el registro de actividad con la categoría
**Restauración**.

## Credenciales

Las credenciales se guardan por base en el Administrador de credenciales de
Windows, no en la base SQLite. La ventana de credenciales permite:

- **Servidor**: usuario y contraseña de Firebird.
- **Fichero**: usuario de Firebird y un archivo de texto cuya primera línea
  contiene la contraseña. `nbackup` usa la opción `-FETCH_PASSWORD`; no es una
  conexión embebida y la copia sigue necesitando el servidor.
- **Windows**: autenticación integrada `Win_Sspi`. El servidor debe tenerla
  habilitada.

En el tipo **Servidor**, el botón **Mostrar/Ocultar** permite ver la contraseña
que se está escribiendo; la contraseña guardada no se recupera ni se muestra en
la ventana.

El botón **Comprobar conexión** valida las credenciales actuales con `isql`
antes de guardarlas. Los resultados correctos y fallidos se muestran en la
ventana y se registran en el historial de actividad.

Los errores de validación y de comprobación de la conexión se muestran en la
propia ventana, debajo de los campos, sin abrir cuadros de diálogo.

## Rutas de herramientas

Al arrancar, la aplicación detecta `gbak.exe`, `nbackup.exe` e `isql.exe` a
partir de la instalación local de Firebird. El panel de entorno de la ventana
principal muestra el estado de las tres herramientas.

En **Configuración > Rutas de herramientas...** se muestran las rutas efectivas
y se pueden sustituir por rutas propias. Una ruta vacía o el botón **Restaurar
automático** vuelven a usar la detección automática. Los cambios se guardan en
la configuración y se aplican a las copias, restauraciones, verificaciones y
comprobaciones de conexión.

Si una ruta configurada no existe, la herramienta aparece como no instalada en
el panel de entorno y las operaciones que la necesitan se rechazan con un error.

## Retención

Tras una copia completa correcta se retiran las cadenas completas más antiguas
que excedan el número configurado. La retención incluye la copia completa y
sus incrementales, elimina los archivos `.nbk` del destino actual y marca las
ejecuciones como retiradas en el historial. Nunca elimina el archivo completo
mientras conserve incrementales que dependan de él. Las cadenas de otros
directorios de destino no se tocan.

La retención de copias lógicas es independiente: tras una nueva copia correcta
se eliminan los archivos `.fbk` más antiguos que excedan el número configurado.
Cada copia lógica es independiente; no hay cadenas que romper.

Si se guarda una retención más restrictiva que la actual y existen más cadenas o
copias que el nuevo límite, la aplicación muestra un aviso con la lista de
archivos afectados. Se piden dos confirmaciones explícitas. Si se cancela
cualquiera de ellas, no se guarda el cambio. Si se aceptan, se guarda la nueva
retención y se aplica inmediatamente a las cadenas o copias que sobran.

La retención no se condiciona a la verificación de restauración; sigue
aplicándose cuando termina una copia completa o lógica correcta.

Para evitar que el historial de copias crezca indefinidamente, se conservan como
máximo las últimas `2 × retención` cadenas completas de cada base de datos,
contando tanto las activas como las retiradas y sus incrementales. Las cadenas
completamente retiradas más antiguas que sobren se eliminan de `BACKUP_RUNS`;
nunca se eliminan cadenas activas. Esta limpieza se aplica tras la retención y
también al arrancar, y no modifica el registro de actividad.

El historial de copias lógicas aplica el mismo criterio con el número de copias
lógicas configurado.

## Verificación automática de restauración

Cada base de datos registrada se verifica automáticamente cada **7 días**
mientras el servicio de Windows o la aplicación estén en ejecución. La primera
vez que no hay una verificación previa en el registro de actividad se intenta
en el siguiente ciclo del planificador (unos 30 segundos después de iniciarlo).

La comprobación busca la última ejecución física correcta activa y la última
copia lógica correcta activa. Si existen, restaura cada una por separado en su
propia carpeta temporal única. Después:

1. Comprueba que `nbackup -R` (cadena física) o `gbak -c` (copia lógica)
   termina correctamente y genera la base.
2. Abre la base restaurada con `isql` usando las credenciales guardadas.
3. Recorre todas las tablas de usuario y comprueba que se puede consultar cada
   una de ellas. Intenta leer la primera fila de cada tabla; las tablas vacías
   también deben poder consultarse sin error. No usa recuentos de registros ni
   compara datos con la base original.
4. Elimina exclusivamente la carpeta temporal creada por la propia verificación.

No se modifica la base de datos original ni se crean marcas o registros en ella.
La base restaurada es una instantánea histórica, por lo que no se compara con los
datos actuales de producción. El resultado se registra en la actividad con la
categoría **Verificación**, indicando el método, las copias utilizadas, el
resultado y el detalle de la comprobación. Cada método verificado genera su
propia entrada. La operación requiere que el servidor Firebird esté en
ejecución, que existan credenciales guardadas y que `isql` esté disponible;
además, `nbackup` es necesario para la verificación física y `gbak` para la
lógica. Si falta una herramienta se registra un aviso y se continúa con el
método que sí se pueda verificar.

El detalle completo del criterio y de sus limitaciones está en
[RESTAURACION.md](RESTAURACION.md).

## Robustez de ejecución

Antes de lanzar una copia se comprueba que el directorio de destino sea
accesible, admita escritura y tenga espacio libre. El requisito se estima a
partir del tamaño del archivo `.fdb` registrado, más un margen del 10 % con un
mínimo de 1 MB. En las incrementales se usa el tamaño de la base completa como
estimación conservadora. Si no se puede determinar el tamaño de la base o no
hay espacio suficiente, la copia no se inicia y se registra un error.

Antes de restaurar, tanto de forma manual como en la verificación automática, se
comprueban el acceso, la escritura y el espacio libre de la carpeta de destino.
En las copias físicas el espacio se estima sumando los archivos `.nbk` de la
cadena elegida; en las copias lógicas se usa el tamaño de la base de origen
guardado al generar la copia. En ambos casos se añade el mismo margen. Si la
comprobación falla, la restauración no se inicia y se registra un error.

Los procesos de `nbackup` y `gbak` tienen un timeout fijo de 2 horas y los de
`isql` de 5 minutos. No existe cancelación manual de procesos. Si se alcanza el
timeout, el proceso se termina automáticamente, la operación se marca como
fallida y se registra el error.

No se intenta recuperar ni desbloquear una operación interrumpida o un bloqueo
de `nbackup` o `gbak`. El error del proceso se registra y la aplicación no
modifica la base de datos original para resolverlo.

No se realiza una detección específica de carpetas de red o sincronizadas ni de
la cuota de un servicio de nube. Todos los destinos se tratan igual: se intenta
comprobar el acceso, la escritura y el espacio que informa el sistema de
archivos. Si el destino no está disponible o no se puede escribir, se registra
un error. Cualquier fallo posterior de `nbackup` o `gbak` también se registra.

Estos errores se guardan en el registro de actividad con severidad de error y,
si las notificaciones de Windows están activadas para ese tipo de tarea, se
muestran al usuario.

## Registro de actividad

El registro de actividad se muestra en la zona principal de la ventana,
filtrado por la base de datos seleccionada en el árbol. Al cambiar de base, el
registro se actualiza automáticamente. Cada entrada muestra fecha, tarea,
resultado y mensaje; al seleccionarla se ve el detalle. El menú
**Backups > Ver registro...** sigue disponible para abrir el registro global
de todas las bases.

Las ejecuciones físicas usan la categoría **Copia** y las lógicas la categoría
**Copia lógica**.

El separador horizontal entre la lista y el detalle permite arrastrarlo hacia
arriba para ampliar el área de detalle y leer mejor los mensajes de error o de
éxito de la entrada seleccionada.

Al eliminar una base de datos del registro se eliminan también su
programación, sus credenciales guardadas, su historial de ejecuciones y todas
sus entradas en el registro de actividad. Los archivos de copia y la base de
datos no se borran.

- Verde: copia física o lógica, conexión, restauración, verificación o limpieza
  completada correctamente.
- Naranja: avisos o tareas que requieren atención, como ejecuciones perdidas u
  omitidas.
- Rojo: fallos de ejecución, conexión, retención, restauración o verificación.

## Notificaciones y alertas

El menú principal **Configuración > Notificaciones y alertas...** abre las
preferencias de notificaciones y alertas. Las notificaciones se pueden activar
o desactivar globalmente y filtrar por
resultado (**Correcto**, **Atención**, **Error**) y por tarea (**Copia física**,
**Copia lógica**, **Restauración**, **Verificación**, **Agenda**, **Retención** y
**Conexión**).

Las notificaciones se muestran al usuario que tiene abierta la aplicación mediante
el icono de FirebirdBackups en el área de notificaciones de Windows. El título
indica el resultado y la tarea, y el texto incluye la base de datos, el mensaje
del registro y su detalle. El detalle se recorta si es demasiado largo para una
notificación del sistema. Al hacer doble clic en el icono se recupera la ventana
principal.

Por defecto todas las combinaciones están activadas. Solo se notifican las
entradas nuevas generadas mientras la aplicación está abierta; al arrancar no se
reenvía el historial anterior.

No se envían correos electrónicos. Sin un servidor SMTP ni un servicio externo
no es posible enviar correo de forma autónoma desde el escritorio; `mailto:` o
MAPI abrirían el cliente de correo y no sirven para avisos automáticos.

## Antigüedad máxima de la última copia correcta

La misma ventana permite activar una alerta de antigüedad máxima. El valor por
defecto es 7 días y la alerta viene desactivada.

Para cada base de datos registrada se consulta la última copia correcta que
sigue disponible, sin distinguir entre `nbackup` y `gbak`. Si han pasado más
días que el límite configurado, se registra un aviso con categoría **Agenda** y
severidad **Atención**. Si una base nunca ha tenido una copia correcta, se
cuenta el tiempo desde su alta.

La alerta se registra aunque las notificaciones de Windows estén desactivadas;
para que además aparezca en Windows deben estar activados el resultado
**Atención** y la tarea **Agenda**. Se avisa una vez por estado y el aviso se
reinicia cuando se consigue una nueva copia correcta. La comprobación solo se
ejecuta mientras el servicio de Windows o la aplicación están en ejecución.

## Progreso de copias y restauraciones

La ventana principal y las ventanas de configuración física y lógica muestran
una barra de progreso mientras hay una copia en curso. En la ventana principal
la barra aparece en la parte inferior de la zona de trabajo, debajo del
registro, y se oculta al terminar la copia.

La ventana principal muestra también una barra estimada mientras se genera una
base de datos desde una copia manualmente o durante las restauraciones de
verificación. La etiqueta indica el método (`nbackup` o `gbak`) y la base.

`nbackup` y `gbak` no exponen un porcentaje de avance. La barra utiliza una
estimación basada en el tiempo transcurrido y en el tamaño de la base de datos,
por lo que no representa un porcentaje exacto.

Al finalizar correctamente una copia lanzada con **Ejecutar ahora**, no se abre
un cuadro de diálogo de confirmación: la barra permanece al 100 % y el estado
muestra «Copia completada» o «Copia lógica completada» durante tres segundos.

## Arquitectura prevista

```text
Interfaz VCL / icono de bandeja
             |
        Casos de uso
             |
  +----------+----------+----------+----------+
  |          |          |          |          |
Procesos  Scheduler  Retención  Verificación  Alertas
gbak/nbackup                         |
             Repositorio local e historial
                         |
            Almacén de credenciales de Windows
```

La interfaz de usuario, la lógica de políticas, la persistencia, la ejecución de procesos, la programación y las notificaciones permanecerán separadas para que la lógica crítica pueda probarse sin depender de la UI.

## Referencias

- [Documentación oficial de `nbackup`](https://firebirdsql.org/file/documentation/html/en/firebirddocs/nbackup/firebird-nbackup.html)
- [Documentación oficial de `gbak`](https://firebirdsql.org/file/documentation/html/en/firebirddocs/gbak/firebird-gbak.html)
- [Documentación de Firebird](https://firebirdsql.org/en/documentation/)
