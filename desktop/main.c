#define UNICODE
#include <windows.h>
#include <shlobj.h>
#include <stdio.h>
static void fail(const WCHAR *msg){
 MessageBoxW(NULL,msg,L"U picatura",MB_ICONERROR);ExitProcess(1);
}
static void unpack(int id,const WCHAR *file) {
 HRSRC res=FindResourceW(NULL,MAKEINTRESOURCEW(id),RT_RCDATA);
 DWORD n=SizeofResource(NULL,res),written=0;
 void *p=LockResource(LoadResource(NULL,res));
 if(!n||!p)fail(L"Pacchetto incompleto.");
 HANDLE h=CreateFileW(file,GENERIC_WRITE,0,NULL,CREATE_ALWAYS,FILE_ATTRIBUTE_NORMAL,NULL);
 if(h==INVALID_HANDLE_VALUE||!WriteFile(h,p,n,&written,NULL)||written!=n)fail(L"Impossibile scrivere il pacchetto in AppData. Controlla spazio e permessi.");
 CloseHandle(h);
}
int WINAPI WinMain(HINSTANCE a,HINSTANCE b,LPSTR args,int show) {
 HANDLE lock=CreateMutexW(NULL,FALSE,L"Local\\UPicaturaDesktop100");
 if(!lock||GetLastError()==ERROR_ALREADY_EXISTS)fail(L"Il launcher e' gia' aperto.");
 WCHAR dir[MAX_PATH+64],ps[MAX_PATH+90],cmd[2048];
 if(FAILED(SHGetFolderPathW(NULL,CSIDL_LOCAL_APPDATA,NULL,0,dir)))fail(L"AppData non disponibile.");
 wcscat(dir,L"\\UPicaturaDesktop");
 CreateDirectoryW(dir,NULL);
 if(!SetCurrentDirectoryW(dir))fail(L"Impossibile aprire UPicaturaDesktop.");
 unpack(101,L"Start.ps1");unpack(102,L"Worker.ps1");unpack(103,L"Runner.zip");unpack(104,L"mark.png");unpack(105,L"Window.xaml");unpack(106,L"SaveFunctions.ps1");
 unpack(107,L"Health.ps1");unpack(108,L"Hero.png");unpack(109,L"Kerosene.ps1");
#include "extras.h"
 if(!GetSystemDirectoryW(ps,MAX_PATH))fail(L"Windows PowerShell non disponibile.");
 wcscat(ps,L"\\WindowsPowerShell\\v1.0\\powershell.exe");
 swprintf(cmd,2048,L"\"%ls\" -NoLogo -NoProfile -STA -ExecutionPolicy RemoteSigned -File \"%ls\\Shell.ps1\"",ps,dir);
 STARTUPINFOW si={0};si.cb=sizeof(si); PROCESS_INFORMATION pi={0};
 if(!CreateProcessW(ps,cmd,NULL,NULL,FALSE,CREATE_NO_WINDOW,NULL,dir,&si,&pi))fail(L"Impossibile avviare Windows PowerShell.");
 WaitForSingleObject(pi.hProcess,INFINITE);DWORD code=1; GetExitCodeProcess(pi.hProcess,&code);
 CloseHandle(pi.hProcess);CloseHandle(pi.hThread);CloseHandle(lock);
 if(code)fail(L"Interfaccia non avviata. Controlla Windows PowerShell e %LOCALAPPDATA%\\UPicaturaDesktop\\startup.log.");
 return 0;
}
