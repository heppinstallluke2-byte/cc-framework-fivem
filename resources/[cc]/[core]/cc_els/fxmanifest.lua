fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'cc_els'
author 'Capital Creed'
version '1.0.7'

dependencies {
    'WL-Vehicles'
}

files {
    'config.json',
    'patterns/*.json',
    'vcfs/_list.json',
    'vcfs/LAS10.json',
    'vcfs/LAS11.json',
    'vcfs/LAS12.json',
    'vcfs/LAS13.json',
    'vcfs/LAS14.json',
    'vcfs/LAS15.json',
    'vcfs/LAS16.json',
    'vcfs/FA38.json',
    'vcfs/FA39.json',
    'vcfs/FA40.json',
    'vcfs/ERT30.json',
    'vcfs/ERT31.json',
    'vcfs/ERT32.json',
    'vcfs/ERT33.json',
    'vcfs/ERT34.json',
    'vcfs/ERT35.json',
    'vcfs/ERT36.json',
    'vcfs/ERT37.json',
    'vcfs/ERT38.json',
    'vcfs/ERT39.json',
    'vcfs/ERT40.json',
    'vcfs/ERT41.json',
    'vcfs/ERT42.json',
    'vcfs/ERT43.json',
    'vcfs/ERT44.json',
    'vcfs/ERT45.json',
    'vcfs/ERT46.json',
    'vcfs/ERT47.json',
    'vcfs/ERT48.json',
    'vcfs/ERT49.json',
    'vcfs/CID1.json',
    'vcfs/CID2.json',
    'vcfs/CID3.json',
    'vcfs/CID4.json',
    'vcfs/BTP1.json',
    'vcfs/BTP2.json',
    'vcfs/BTP16.json',
    'vcfs/elsJson.schema.json',
    'dlc_xcustom/*.awc',
    'data/xcustom_sounds.dat54.nametable',
    'data/xcustom_sounds.dat54.rel'
}

client_scripts {
    'client/*.lua'
}

server_scripts {
    'server/*.lua'
}

export 'ELSStageChangeForVehicle'

data_file 'AUDIO_WAVEPACK' 'dlc_xcustom'
data_file 'AUDIO_SOUNDDATA' 'data/xcustom_sounds.dat'



