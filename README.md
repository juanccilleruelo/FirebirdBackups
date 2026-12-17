# FirebirdBackups

Gestor de copias de seguridad Firebird para Windows, desarrollado en Delphi. Está pensado para el cliente o administrador que necesita una operación sencilla y fiable, no un administrador completo de bases de datos.

La aplicación orquesta las utilidades oficiales de Firebird (`gbak` y `nbackup`): configura las bases, ejecuta las copias, conserva los artefactos necesarios, registra evidencias, avisa de fallos y comprueba periódicamente que una copia se puede restaurar.

## Estado

Proyecto en fase de definición. Aún no contiene código de la aplicación.

El plan inicial está disponible en [PLAN.md](PLAN.md) y las reglas de trabajo específicas del producto en [`.agents/skills/firebird-backup-manager/SKILL.md`](.agents/skills/firebird-backup-manager/SKILL.md).

## Alcance del MVP

- Registrar varias bases Firebird mediante ruta `.fdb` o alias, junto con sus credenciales seguras.
- Registrar y validar las rutas físicas a `gbak.exe` y `nbackup.exe`.
- Ejecutar copias lógicas con `gbak`, copias físicas completas/incrementales con `nbackup` y políticas combinadas.
- Programar copias y aplicar retención, respetando las dependencias de las cadenas incrementales.
- Usar destinos locales, compartidos de red o carpetas sincronizadas.
- Conservar historial de cada ejecución: fechas, duración, tamaño, resultado y diagnóstico saneado.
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

1. Crear el proyecto VCL y la estructura de unidades indicada en el plan.
2. Definir las versiones de Firebird compatibles e inspeccionar la ayuda real de las herramientas que se soportarán.
3. Implementar el modelo de configuración, las validaciones y el almacenamiento seguro de credenciales.
4. Construir el ejecutor de procesos y la primera copia manual con evidencia completa.

## Referencias

- [Documentación oficial de `nbackup`](https://firebirdsql.org/file/documentation/html/en/firebirddocs/nbackup/firebird-nbackup.html)
- [Documentación de Firebird](https://firebirdsql.org/en/documentation/)
