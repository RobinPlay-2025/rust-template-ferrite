namespace Carbon.Plugins
{
    [Info("FerriteHello", "rust-template-ferrite", "1.0.0")]
    [Description("Minimal Carbon plugin for Rust on Ferrite.")]
    public class FerriteHello : CarbonPlugin
    {
        private void Init()
        {
            Puts("FerriteHello loaded.");
        }
    }
}
