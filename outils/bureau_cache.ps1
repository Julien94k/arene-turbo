# Lance un programme sur un bureau Windows caché (CreateDesktop) et attend sa fin : ses fenêtres
# existent et dessinent normalement, mais n'apparaissent jamais à l'écran et ne volent pas le focus.
# Utilisé par outils/capturer.sh.
# Les sorties du programme vont dans celles de ce script (redirigées par l'appelant).
#
# usage : BUREAU_CACHE_COMMANDE="programme<retour ligne>argument<retour ligne>…" \
#         powershell -NoProfile -ExecutionPolicy Bypass -File outils/bureau_cache.ps1 <secondes max>
# (la commande passe par l'environnement : PowerShell prendrait les « --path », « -- » de Godot pour
# ses propres paramètres). Code de sortie : celui du programme, 124 s'il a dépassé le délai.
$Secondes = [int]$args[0]
$commande = $env:BUREAU_CACHE_COMMANDE -split "`n"

Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;

public static class BureauCache {
	[StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
	public struct STARTUPINFO {
		public int cb; public string lpReserved; public string lpDesktop; public string lpTitle;
		public int dwX, dwY, dwXSize, dwYSize, dwXCountChars, dwYCountChars, dwFillAttribute, dwFlags;
		public short wShowWindow, cbReserved2;
		public IntPtr lpReserved2, hStdInput, hStdOutput, hStdError;
	}
	[StructLayout(LayoutKind.Sequential)]
	public struct PROCESS_INFORMATION { public IntPtr hProcess, hThread; public int dwProcessId, dwThreadId; }

	[DllImport("user32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
	static extern IntPtr CreateDesktop(string nom, IntPtr device, IntPtr devmode, int flags, uint acces, IntPtr securite);
	[DllImport("user32.dll")] static extern bool CloseDesktop(IntPtr bureau);
	[DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
	static extern bool CreateProcess(string appli, string ligne, IntPtr pa, IntPtr ta, bool heriter, uint flags,
		IntPtr env, string dossier, ref STARTUPINFO si, out PROCESS_INFORMATION pi);
	[DllImport("kernel32.dll")] static extern uint WaitForSingleObject(IntPtr h, uint ms);
	[DllImport("kernel32.dll")] static extern bool GetExitCodeProcess(IntPtr h, out uint code);
	[DllImport("kernel32.dll")] static extern bool TerminateProcess(IntPtr h, uint code);
	[DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
	[DllImport("kernel32.dll")] static extern IntPtr GetStdHandle(int n);

	public static int Lancer(string ligne, int secondes) {
		// un bureau par lancement : les tests en parallèle ne se gênent pas
		string nom = "rpg_tests_" + Guid.NewGuid().ToString("N");
		IntPtr bureau = CreateDesktop(nom, IntPtr.Zero, IntPtr.Zero, 0, 0x10000000u /* GENERIC_ALL */, IntPtr.Zero);
		if (bureau == IntPtr.Zero) throw new Exception("CreateDesktop : erreur " + Marshal.GetLastWin32Error());
		try {
			var si = new STARTUPINFO();
			si.cb = Marshal.SizeOf(si);
			si.lpDesktop = nom;
			si.dwFlags = 0x100; // STARTF_USESTDHANDLES
			si.hStdInput = GetStdHandle(-10);
			si.hStdOutput = GetStdHandle(-11);
			si.hStdError = GetStdHandle(-12);
			PROCESS_INFORMATION pi;
			if (!CreateProcess(null, ligne, IntPtr.Zero, IntPtr.Zero, true, 0, IntPtr.Zero, null, ref si, out pi))
				throw new Exception("CreateProcess : erreur " + Marshal.GetLastWin32Error());
			uint code = 124;
			if (WaitForSingleObject(pi.hProcess, (uint)secondes * 1000u) == 0) GetExitCodeProcess(pi.hProcess, out code);
			else TerminateProcess(pi.hProcess, 124);
			CloseHandle(pi.hThread);
			CloseHandle(pi.hProcess);
			return (int)code;
		} finally {
			CloseDesktop(bureau);
		}
	}
}
"@

function Citer([string]$a) {
	if ($a -notmatch '[\s"]') { return $a }
	return '"' + ($a -replace '(\\*)"', '$1$1\"' -replace '(\\+)$', '$1$1') + '"'
}

$ligne = ($commande | ForEach-Object { Citer $_ }) -join ' '
exit [BureauCache]::Lancer($ligne, $Secondes)
