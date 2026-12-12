using System.Collections.Generic;
using Ferrite;
using Newtonsoft.Json;
using Oxide.Core;
using UnityEngine;

namespace Carbon.Plugins
{
    [Info("FerriteExample", "RobinPlay-2025", "1.0.0")]
    [Description("Пример плагина для Carbon на движке Ferrite.")]
    public class FerriteExample : CarbonPlugin
    {
        private class Configuration
        {
            [JsonProperty("Настройки")]
            public PluginSettings Settings = new PluginSettings();

            internal class PluginSettings
            {
                [JsonProperty("Высота телепорта")]
                public float TeleportHeight = 100f;
            }
        }

        private Configuration config;
        private Timer repeatTimer;

        protected override void LoadConfig()
        {
            base.LoadConfig();
            try
            {
                config = Config.ReadObject<Configuration>();
                if (config == null) LoadDefaultConfig();
            }
            catch
            {
                LoadDefaultConfig();
            }
            SaveConfig();
        }

        protected override void LoadDefaultConfig()
        {
            config = new Configuration();
        }

        protected override void SaveConfig()
        {
            Config.WriteObject(config);
        }

        protected override void LoadDefaultMessages()
        {
            lang.RegisterMessages(new Dictionary<string, string> { ["Teleported"] = "You were teleported up." }, this);
            lang.RegisterMessages(new Dictionary<string, string> { ["Teleported"] = "Вы телепортированы вверх." }, this, "ru");
        }

        private void Init()
        {
            permission.RegisterPermission("ferriteexample.teleport", this);
        }

        private void OnServerInitialized(bool initial)
        {
            Puts($"The server is ready. Engine type check: {typeof(Vector3).FullName}.");
        }

        private void Unload()
        {
            repeatTimer?.Destroy();
        }

        [ChatCommand("fetele")]
        private void TeleportCommand(BasePlayer player, string command, string[] args)
        {
            if (!permission.UserHasPermission(player.UserIDString, "ferriteexample.teleport")) return;
            Vector3 position = player.transform.position + new Vector3(0f, config.Settings.TeleportHeight, 0f);
            player.Teleport(position);
            player.ChatMessage(lang.GetMessage("Teleported", this, player.UserIDString));
        }

        [ConsoleCommand("ferriteexample.info")]
        private void InfoCommand(ConsoleSystem.Arg arg)
        {
            Puts("FerriteExample is running. Players online: " + BasePlayer.activePlayerList.Count);
        }

        private void OnPlayerConnected(BasePlayer player)
        {
            repeatTimer ??= timer.Every(30f, () => CheckPlayer(player));
        }

        private void CheckPlayer(BasePlayer player)
        {
            if (player?.IsConnected != true || !player.gameObject.TryGetComponent<Collider>(out _)) return;
            Puts($"{player.displayName} is at {player.transform.position}, layer mask {(int)player.gameObject.layer}.");
        }
    }
}
