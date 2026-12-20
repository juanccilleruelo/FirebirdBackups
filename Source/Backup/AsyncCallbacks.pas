unit AsyncCallbacks;

interface

uses
  System.Classes,
  System.Generics.Collections,
  System.SyncObjs;

type
  TAsyncCallbackQueue = class
  private
    FCallbacks: TList<TThreadProcedure>;
    FLock: TCriticalSection;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Enqueue(const ACallback: TThreadProcedure);
    procedure Process;
  end;

implementation

constructor TAsyncCallbackQueue.Create;
begin
   inherited Create;
   FCallbacks := TList<TThreadProcedure>.Create;
   FLock := TCriticalSection.Create;
end;

destructor TAsyncCallbackQueue.Destroy;
begin
   FCallbacks.Free;
   FLock.Free;
   inherited Destroy;
end;

procedure TAsyncCallbackQueue.Enqueue(const ACallback: TThreadProcedure);
begin
   FLock.Enter;
   try
      FCallbacks.Add(ACallback);
   finally
      FLock.Leave;
   end;
end;

procedure TAsyncCallbackQueue.Process;
var
   Callback : TThreadProcedure;
begin
   while True do begin
      FLock.Enter;
      try
         if FCallbacks.Count = 0 then begin
            Exit;
         end;
         Callback := FCallbacks[0];
         FCallbacks.Delete(0);
      finally
         FLock.Leave;
      end;
      Callback();
   end;
end;

end.
