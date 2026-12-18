# FirebirdBackups

Gestor de copias de seguridad Firebird para Windows, desarrollado en Delphi. Está pensado para el cliente o administrador que necesita una operación sencilla y fiable, no un administrador completo de bases de datos.

La aplicación orquesta las utilidades oficiales de Firebird (`gbak` y `nbackup`): configura las bases, ejecuta las copias, conserva los artefactos necesarios, registra evidencias, avisa de fallos y comprueba periódicamente que una copia se puede restaurar.

## Estado

Proyecto en desarrollo activo. La versión actual registra bases, configura y
ejecuta copias físicas con `nbackup` (manuales y programadas), aplica
retención y mantiene un registro de actividad. Las copias lógicas con `gbak`
y la verificación de restauraciones están pendientes.

El plan inicial está disponible en [PLAN.md](PLAN.md) y las reglas de trabajo específicas del producto en [`.agents/skills/firebird-backup-manager/SKILL.md`](.agents/skills/firebird-backup-manager/SKILL.md).

## Alcance del MVP

- Registrar varias bases Firebird mediante ruta `.fdb` o alias, junto con sus credenciales seguras.
- Registrar y validar las rutas físicas a `gbak.exe` y `nbackup.exe`.
- Ejecutar copias lógicas con `gbak`, copias físicas completas/incrementales con `nbackup` y políticas combinadas.
- Programar copias y aplicar retención, respetando las dependencias de las cadenas incrementales.
- Usar destinos locales, compartidos de red o carpetas sincronizadas.
- Conservar el historial reciente de cada ejecución: fechas, duración, tamaño, resultado y diagnóstico saneado.
- Restaurar guiado exclusivamente hacia una ubicación nueva.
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

## Agenda y copias programadas

Cada base dispone de una agenda con:

- Una casilla global que activa o desactiva la agenda.
- Una casilla independiente para la copia incremental.
- Copia completa semanal, con día y hora.
- Copia incremental diaria, con hora.
- Directorio de destino y número de cadenas completas a conservar.

En el árbol de bases, cada entrada muestra un tick verde cuando su agenda está
activa y un aspa gris cuando está inactiva.

Los nodos de copia no muestran tick; solo el nodo de la base refleja el estado
de su agenda.

Cada copia correcta se añade como nodo hijo de su base de datos, con su tipo y
fecha. Las copias incrementales se muestran como hijos de su copia completa.
Las copias retiradas por la retención permanecen en el árbol con la marca
«retirada»; las copias fallidas no se añaden.

La casilla **Mostrar retiradas** de la barra del árbol, activada por defecto,
muestra u oculta los nodos retirados. Con clic derecho sobre una copia completa
o incremental se abre un menú contextual propio con la opción **Eliminar** al
final. Al eliminar se borran definitivamente del disco los archivos `.nbk`; de
esas copias solo queda constancia en el historial, marcadas como retiradas. Si
se elimina una copia completa se eliminan también todas sus copias
incrementales. La operación queda registrada en la actividad.

El planificador interno se ejecuta mientras FirebirdBackups está abierto. No se
integra todavía con el Programador de tareas de Windows ni con un servicio.
Si la aplicación estaba cerrada cuando llegó una hora programada, la ejecución
se registra como perdida y no se recupera automáticamente. Si la copia completa
y la incremental coinciden en la misma franja horaria, se ejecuta la completa y
se omite la incremental de esa franja.

Los botones **Ejecutar ahora** realizan la copia inmediatamente, aunque la
agenda esté desactivada. La incremental exige una copia completa previa dentro
del directorio de destino.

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

## Retención

Tras una copia completa correcta se retiran las cadenas completas más antiguas
que excedan el número configurado. La retención incluye la copia completa y
sus incrementales, elimina los archivos `.nbk` del destino actual y marca las
ejecuciones como retiradas en el historial. Nunca elimina el archivo completo
mientras conserve incrementales que dependan de él. Las cadenas de otros
directorios de destino no se tocan.

Para evitar que el historial de copias crezca indefinidamente, se conservan como
máximo las últimas `2 × retención` cadenas completas de cada base de datos,
contando tanto las activas como las retiradas y sus incrementales. Las cadenas
completamente retiradas más antiguas que sobren se eliminan de `BACKUP_RUNS`;
nunca se eliminan cadenas activas. Esta limpieza se aplica tras la retención y
también al arrancar, y no modifica el registro de actividad.

## Registro de actividad

El registro de actividad se muestra en la zona principal de la ventana,
filtrado por la base de datos seleccionada en el árbol. Al cambiar de base, el
registro se actualiza automáticamente. Cada entrada muestra fecha, tarea,
resultado y mensaje; al seleccionarla se ve el detalle. El menú
**Backups > Ver registro...** sigue disponible para abrir el registro global
de todas las bases.

El separador horizontal entre la lista y el detalle permite arrastrarlo hacia
arriba para ampliar el área de detalle y leer mejor los mensajes de error o de
éxito de la entrada seleccionada.

Al eliminar una base de datos del registro se eliminan también su
programación, sus credenciales guardadas, su historial de ejecuciones y todas
sus entradas en el registro de actividad. Los archivos de copia y la base de
datos no se borran.

- Verde: copia, conexión o limpieza completada correctamente.
- Naranja: avisos o tareas que requieren atención, como ejecuciones perdidas u
  omitidas.
- Rojo: fallos de ejecución, conexión o retención.

## Progreso de las copias

La ventana principal y la ventana de configuración de copias muestran una
barra de progreso mientras hay una copia en curso. En la ventana principal la
barra aparece en la parte inferior de la zona de trabajo, debajo del registro,
y se oculta al terminar la copia.

`nbackup` no expone un porcentaje de avance. La barra utiliza una estimación
basada en el tiempo transcurrido y en el tamaño de la base de datos, por lo que
no representa un porcentaje exacto.

Al finalizar correctamente una copia lanzada con **Ejecutar ahora**, no se abre
un cuadro de diálogo de confirmación: la barra permanece al 100 % y el estado
muestra «Copia completada» durante tres segundos.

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

## Próximos pasos

1. Implementar copias lógicas con `gbak`.
2. Implementar la restauración guiada y la verificación periódica.
3. Integrar la agenda con el Programador de tareas de Windows o con un servicio.
4. Añadir una vista previa y una limpieza manual de la retención.

## Referencias

- [Documentación oficial de `nbackup`](https://firebirdsql.org/file/documentation/html/en/firebirddocs/nbackup/firebird-nbackup.html)
- [Documentación de Firebird](https://firebirdsql.org/en/documentation/)
