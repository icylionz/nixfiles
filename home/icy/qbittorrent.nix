{
  config,
  pkgs,
  ...
}: let
  # Stock icons with their fixed colors swapped for the Stylix palette.
  icons = with config.lib.stylix.colors.withHashtag;
    pkgs.runCommand "qbittorrent-stylix-icons" {} ''
      mkdir $out
      cp ${pkgs.qbittorrent.src}/src/icons/*.svg $out/
      chmod -R u+w $out
      rm $out/qbittorrent-tray*.svg
      sed -i -E \
        -e 's/#(1e90ff|4169e1|6495ed)\b/${base05}/Ig' \
        -e 's/#(f00|ff0000)\b/${base08}/Ig' \
        -e 's/#(ff8c00|cd853f)\b/${base09}/Ig' \
        -e 's/#(32cd32|008000|3cb371)\b/${base0B}/Ig' \
        -e 's/#008080\b/${base0C}/Ig' \
        -e 's/#8250df\b/${base0E}/Ig' \
        -e 's/#(808080|9aa0a6)\b/${base03}/Ig' \
        $out/*.svg
    '';
in {
  home.packages = [pkgs.qbittorrent];

  xdg.configFile."qBittorrent/themes/default/icons/light".source = icons;
  xdg.configFile."qBittorrent/themes/default/icons/dark".source = icons;

  # Stylix's Qt target themes the widgets; these are qBittorrent's own hardcoded colors.
  xdg.configFile."qBittorrent/themes/default/config.json".text = let
    colors = with config.lib.stylix.colors.withHashtag; {
      "Log.TimeStamp" = base03;
      "Log.Info" = base0D;
      "Log.Warning" = base09;
      "Log.Critical" = base08;
      "Log.BannedPeer" = base08;

      "TransferList.Downloading" = base0B;
      "TransferList.ForcedDownloading" = base0B;
      "TransferList.DownloadingMetadata" = base0B;
      "TransferList.ForcedDownloadingMetadata" = base0B;
      "TransferList.StalledDownloading" = base04;
      "TransferList.Uploading" = base0D;
      "TransferList.ForcedUploading" = base0D;
      "TransferList.StalledUploading" = base04;
      "TransferList.QueuedDownloading" = base0A;
      "TransferList.QueuedUploading" = base0A;
      "TransferList.CheckingDownloading" = base0C;
      "TransferList.CheckingUploading" = base0C;
      "TransferList.CheckingResumeData" = base0C;
      "TransferList.Moving" = base0C;
      "TransferList.StoppedDownloading" = base03;
      "TransferList.StoppedUploading" = base0E;
      "TransferList.MissingFiles" = base08;
      "TransferList.Error" = base08;
    };
  in
    builtins.toJSON {
      "colors.light" = colors;
      "colors.dark" = colors;
    };
}
