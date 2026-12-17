---
name: delphi-programming
description: Write, modify, review, or test Delphi desktop application code using this project's formatting, naming, resource-management, and VCL/DFM safety standards. Use for .pas, .dpr, .dproj, and related Delphi units; not for general project planning or non-Delphi source files.
---

# Estándar de programación Delphi

Escribir código Delphi claro, consistente, mantenible y compilable. Antes de modificar una unidad, observar y respetar las convenciones ya presentes cuando entren en conflicto con preferencias generales.

## Formato e indentación

- Usar exactamente 3 espacios por nivel de indentación. No usar tabuladores.
- Mantener las líneas por debajo de 120 caracteres cuando sea razonable; dividir expresiones largas conservando su legibilidad.
- Usar un espacio alrededor de operadores binarios. No poner espacios antes de comas ni de punto y coma.
- Separar declaraciones de métodos con una línea en blanco. Evitar varias instrucciones en una misma línea.
- Declarar variables locales en la sección `var`, limitar su alcance e inicializarlas antes de usarlas. Agrupar variables del mismo tipo solo cuando mejore la lectura.
- Las variables irán una por línea, con su tipo. 
- Los tipos de las variables irán alineados verticalmente para facilitar su lectura y localización. Cuando sea necesario en la misma linea se incluirá un comentario {} con su propósito. 
 - En la declaración de la clase y en general en el interface de cada unit se utilizará una identación de 2 caracteres. Es una excepción a la norma. 

## Bloques y flujo de control

- En funciones y procedimientos, alinear el `begin` principal con la declaración del método.
- En estructuras de control, escribir `begin` al final de la línea de control y alinear su `end` con ella.
- Indentar el contenido un nivel.
- Usar siempre `begin`/`end` en `if`, `for`, `while` y equivalentes, incluso con una sola instrucción, salvo un `if` realmente corto que quepa íntegro y claramente en una sola línea.
- Escribir `then` en la misma línea del `if`; mantener `else if` en una sola línea y poner `else` en una línea separada.

```delphi
procedure TExample.Execute;
begin
   if FCondition then begin
      DoSomething;
   end
   else if FIsPending then begin
      QueueWork;
   end
   else begin
      RejectWork;
   end;
end;

for LI := 0 to LItems.Count - 1 do begin
   ProcessItem(LItems[LI]);
end;
```

## Nombres y diseño

- Usar inglés y nombres descriptivos; evitar abreviaturas ambiguas.
- Prefijos obligatorios: `T` para clases y tipos de clase, `I` para interfaces, `F` para campos privados, `A` para parámetros y las variables locales sin prefijo.
- Dar a cada clase una responsabilidad clara; encapsular campos privados y exponer solamente los métodos y propiedades públicos necesarios.
- Extraer lógica duplicada cuando haya una abstracción clara. No introducir capas, patrones ni genéricos que no simplifiquen una necesidad real.

```delphi
procedure TCustomerService.UpdateCustomer(const ACustomerId: Integer);
var
   LCustomer: TCustomer;
begin
   LCustomer := FCustomerRepository.FindById(ACustomerId);
   try
      LCustomer.Refresh;
   finally
      LCustomer.Free;
   end;
end;
```

## Recursos, errores y comentarios

- Usar `try/finally` para liberar objetos, handles, streams, listas y otros recursos adquiridos.
- Usar `try/except` solo cuando exista una acción de recuperación, traducción o información útil para el usuario. Nunca dejar un `except` vacío ni ocultar una excepción sin registrarla o propagarla de forma justificada.
- Construir el objeto antes del `try` y liberarlo en el `finally`, salvo patrones de propiedad explícitamente documentados por la API usada.
- Comentar, en Inglés, decisiones, restricciones de negocio y comportamientos no evidentes. No describir literalmente lo que ya expresa el código y mantener los comentarios actualizados.

## Unidades, VCL y DFM

- Mantener la interfaz de la unidad mínima; no exponer detalles de implementación sin necesidad.
- No usar el prefijo `U` en nombres de archivos ni de unidades Pascal.
- Una unidad visual usará un nombre funcional corto y tendrá archivos gemelos con el mismo
  nombre: `Main.pas` y `Main.dfm`, por ejemplo. La clase del formulario terminará en
  `Form`: `TMainForm`, `TDatabaseProfileForm` o `TRestoreWizardForm`.
- Una unidad no visual usará el nombre de su responsabilidad, como
  `ConfigurationDatabase.pas` para `TConfigurationDatabase`.
- No crear unidades que colisionen con nombres de RTL, VCL o FMX, tales como `Forms`,
  `Controls`, `Classes`, `Dialogs` o `Graphics`, ni duplicar nombres de unidad
  dentro de las rutas de búsqueda del proyecto.
- Al editar un formulario, mantener sincronizados `.pas` y `.dfm`. No renombrar ni eliminar componentes/eventos declarados por el diseñador sin actualizar ambos lados.
- No declarar los manejadores de evento en el código. Son propiedades del dfm.
- No editar a mano propiedades serializadas del DFM si el diseñador puede gestionarlas con seguridad. Antes de cambios textuales en un DFM, comprobar que el diseñador no sea el editor activo.
- No reorganizar automáticamente cláusulas `uses`, componentes o propiedades solo por estilo si no forma parte de la tarea.
- No realizar en el .pas cosas que sean claramente de creación de objetos visuales y componentes que van en el .dfm. 

## Modificaciones y validación

- Respetar la arquitectura, la versión de Delphi y las dependencias existentes del proyecto.
- Limitar los cambios a la tarea solicitada; no mezclar refactorizaciones no relacionadas.
- Tras modificar código, revisar errores de compilación previsibles: símbolos, visibilidad, tipos, `uses`, ciclo de vida, eventos VCL y compatibilidad de versión.
- Compilar o ejecutar las pruebas pertinentes cuando el entorno y la tarea lo permitan. Si no se puede compilar, indicar claramente qué no se verificó y por qué.

## Distribución

- El resultado distribuible de este proyecto debe ser un único ejecutable de Windows. No añadir DLLs, ficheros de configuración ni otros binarios externos como requisito de ejecución salvo autorización explícita.
- Cuando se requiera SQLite con FireDAC, usar enlazado estático del motor e incluir `FireDAC.Phys.SQLiteWrapper.Stat`; no depender de `sqlite3.dll`.
- Los datos creados por la aplicación, como la base SQLite de configuración, pueden vivir junto al ejecutable o en la ubicación de datos definida por el producto, pero no forman parte del paquete distribuible.

Ejemplos de estructuras de control:


Break, Continue se usarán convenientemente. 
 
Exit	y Exit(Valor)	se usaran con precaución para que no resulte complejo entender lo que hace.  Su mejor uso es al comprobar invariantes de método para salir inmediatamente y así aliviar de código el método. 

Los siguiente es un ejemplo de cuando si y cuando no usar exit y de que modo.

procedure ejemplo;
var i :Integer;
begin
   if not FAbilitado then Exit;
   aquí iría el codigo del método 
end; 

en vez de
 
procedure ejemplo;
var i :Integer;
begin
   if FAbilitado then begin
     aquí iría el codigo del método
   end;   
end;

raise se puede utilizar cuando convenga. 

Goto y with son instrucciones terminantemente prohibidas. 

- if / then / else

if AValue > 0 then begin
   DoSomething;
end
else begin
   DoSomethingElse;
end;

- case / of / else

case AStatus of
    1: DoSomething;
    2: DoSomethingElse;
    else DoDefault;
end;

- for / to / do

for i := 0 to 10 do begin
   Process(I);
end;

for / downto / do

for i := 10 downto 0 do begin
    Process(I);
end;

- for / in / do

for Customer in Customers do begin
    Process(LCustomer);
end;

- while / do

while HasData do begin
    ReadData;
end;

- repeat / until

repeat
    ReadData;
until IsFinished;

- try / finally

MyObject := TObject.Create;
try
    ProcessObject(LObject);
finally
    MyObject.Free;
end;

- try / except

try SaveData;
except
   on E: Exception do begin
     LogError(E.Message);
     raise;
   end;
end;

Ejemplo de declaración de variables, tanto locales como en la clase:

var   DatabasePath  :string;  {Comentario de ejemplo}
    DisplayName  :string;****

A continuación de la palabra clave var se ponde la primera variable. 
Las variables locales no llevan ningún prefijo. Ninguno. Ni un L ni nada. Nombran lo que almacenan lógicamente. No indican el tipo de dato que contienen ni nada de eso. 
El tipo de da datos de todas las variables va encolumnado y para que sea más fácil leerlo. 
Las variables también van encolumnadas a la izquierda. 
si necesitan un comentario explicando su función se pondrá como en el ejemplo. 