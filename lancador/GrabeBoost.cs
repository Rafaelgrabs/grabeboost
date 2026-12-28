// Abre o GrabeBoost.ps1 que está na mesma pasta. O app em si é o PowerShell; este .exe só dá o ícone e o duplo clique.
using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Runtime.InteropServices;

[assembly: AssemblyTitle("Grabe Boost")]
[assembly: AssemblyProduct("Grabe Boost")]
[assembly: AssemblyDescription("Otimizador de PC para CS2")]
[assembly: AssemblyVersion("1.0.0.0")]
[assembly: AssemblyFileVersion("1.0.0.0")]

static class Programa {
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    static extern int MessageBoxW(IntPtr dono, string texto, string titulo, uint tipo);

    static int Main(string[] args) {
        try {
            string pasta = AppDomain.CurrentDomain.BaseDirectory;
            string script = Path.Combine(pasta, "GrabeBoost.ps1");
            if (!File.Exists(script)) throw new FileNotFoundException("Não achei o GrabeBoost.ps1. Deixe o GrabeBoost.exe dentro da pasta do Grabe Boost e use um atalho para abrir de outro lugar.");
            bool desfazer = args.Length == 1 && string.Equals(args[0], "-DesfazerTudo", StringComparison.OrdinalIgnoreCase);
            var p = new ProcessStartInfo();
            p.FileName = Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe");
            p.Arguments = "-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File \"" + script + "\"" + (desfazer ? " -DesfazerTudo" : "");
            p.WorkingDirectory = pasta;
            p.UseShellExecute = false;
            p.CreateNoWindow = true;
            Process.Start(p);
            return 0;
        }
        catch (Exception e) { MessageBoxW(IntPtr.Zero, e.Message, "Grabe Boost", 0x10); return 1; }
    }
}
