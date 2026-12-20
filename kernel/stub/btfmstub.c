// SPDX-License-Identifier: GPL-2.0
/*
 * btfmstub - minimal ASoC codec component that stands in for the BTFM Slimbus
 * codec on malbec.
 *
 * The vendor machine driver (machine_dlkm) always creates BTFM_PROXY DAI links
 * whose codec component is "btfmcodec_dev" with DAIs btaudio_rx/btaudio_tx/
 * btaudio_rx2/btaudio_tx2. Those DAIs are normally provided by
 * btfm_slim_codec, which only probes on a Slimbus controller. On this tablet
 * the Slimbus controller DT node (slim@6c40000) is disabled, so the component
 * never appears and the whole sound card registration stays in -EPROBE_DEFER.
 *
 * Registering this stub component named "btfmcodec_dev" lets the card bind;
 * the BTFM proxy links are unused unless a BT FM path is actually opened.
 */

#include <linux/module.h>
#include <linux/platform_device.h>
#include <sound/soc.h>

static int btfmstub_dai_probe(struct snd_soc_dai *dai)
{
	return 0;
}

#define BTFM_DAI(n) { \
	.name = n, \
	.probe = btfmstub_dai_probe, \
	.playback = { \
		.stream_name = n " Playback", \
		.channels_min = 1, \
		.channels_max = 2, \
		.rates = SNDRV_PCM_RATE_8000_48000, \
		.formats = SNDRV_PCM_FMTBIT_S16_LE, \
	}, \
	.capture = { \
		.stream_name = n " Capture", \
		.channels_min = 1, \
		.channels_max = 2, \
		.rates = SNDRV_PCM_RATE_8000_48000, \
		.formats = SNDRV_PCM_FMTBIT_S16_LE, \
	}, \
}

static struct snd_soc_dai_driver btfmstub_dais[] = {
	BTFM_DAI("btaudio_rx"),
	BTFM_DAI("btaudio_tx"),
	BTFM_DAI("btaudio_rx2"),
	BTFM_DAI("btaudio_tx2"),
};

static const struct snd_soc_component_driver btfmstub_component = {
	.name = "btfmstub",
};

static int btfmstub_probe(struct platform_device *pdev)
{
	return snd_soc_register_component(&pdev->dev, &btfmstub_component,
					  btfmstub_dais,
					  ARRAY_SIZE(btfmstub_dais));
}

static int btfmstub_remove(struct platform_device *pdev)
{
	snd_soc_unregister_component(&pdev->dev);
	return 0;
}

static struct platform_driver btfmstub_driver = {
	.driver = {
		.name = "btfmcodec_dev",
	},
	.probe = btfmstub_probe,
	.remove = btfmstub_remove,
};

static struct platform_device *btfmstub_pdev;

static int __init btfmstub_init(void)
{
	int ret;

	btfmstub_pdev = platform_device_register_simple("btfmcodec_dev",
							PLATFORM_DEVID_NONE,
							NULL, 0);
	if (IS_ERR(btfmstub_pdev))
		return PTR_ERR(btfmstub_pdev);

	ret = platform_driver_register(&btfmstub_driver);
	if (ret) {
		platform_device_unregister(btfmstub_pdev);
		btfmstub_pdev = NULL;
	}
	return ret;
}

static void __exit btfmstub_exit(void)
{
	platform_driver_unregister(&btfmstub_driver);
	if (btfmstub_pdev) {
		platform_device_unregister(btfmstub_pdev);
		btfmstub_pdev = NULL;
	}
}

module_init(btfmstub_init);
module_exit(btfmstub_exit);

MODULE_DESCRIPTION("BTFM Slimbus proxy stub codec for malbec Linux");
MODULE_LICENSE("GPL");
