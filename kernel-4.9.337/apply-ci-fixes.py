#!/usr/bin/env python3
"""Apply compiler-proven HDA fix and fully matched, previously reviewed NVIDIA fixes."""
import pathlib, subprocess, sys
root=pathlib.Path(sys.argv[1])
def run(repo,*args):
    return subprocess.check_output(["git","-C",str(repo),*args],text=True).strip()
def edit(repo,path,before,after,old,new,count=1):
    p=repo/path
    assert run(repo,"hash-object",path)==before,path
    src=p.read_bytes()
    old,new=old.encode(),new.encode()
    assert src.count(old)==count,(path,src.count(old))
    p.write_bytes(src.replace(old,new,count))
    assert run(repo,"hash-object",path)==after,path
    run(repo,"add","--",path)
    print("verified fix",path,after)
k=root/"kernel-4.9"
assert run(k,"write-tree")=="82d7f6acf642e5a187e10285b893fb0cecc6c9dc"
p="sound/pci/hda/patch_hdmi.c"
a=(k/p).read_text()
assert run(k,"hash-object",p)=="c282cd2a3ff3d3c737dc7de3172e0c121e98f7b3"
f=a.index("static int patch_tegra_hdmi(struct hda_codec *codec)\n")
tail=a[f:]
s="\tstruct hdmi_spec *spec;\n\tint err;\n\tstruct hdmi_spec *spec;\n"
assert s in tail
tail=tail.replace(s,"\tstruct hdmi_spec *spec;\n\tint err;\n",1)
c="\tspec = codec->spec;\n\tspec->chmap.ops.chmap_cea_alloc_validate_get_type =\n\t\tnvhdmi_chmap_cea_alloc_validate_get_type;\n\tspec->chmap.ops.chmap_validate = nvhdmi_chmap_validate;\n"
assert c+"\n"+c in tail
tail=tail.replace(c+"\n"+c,c,1)
(k/p).write_text(a[:f]+tail)
assert run(k,"hash-object",p)=="1fd6400a70d906bbcd1535c0dcc26cd4850798fa"
run(k,"add","--",p)
assert run(k,"write-tree")=="61c844ef2d1ad1c93b8b09c8738a5fcb5e83a53c"
run(k,"-c","user.name=Candidate compiler","-c","user.email=build@example.invalid","commit","-m","Remove duplicate Tegra HDMI initialization")
print("verified HDA compiler fix and complete kernel tree")
nv=root/"nvidia"
assert run(nv,"rev-parse","HEAD")=="c1d95b19f28ef492d892eb48762d4cecb9e6fb93"
# Init-only descriptors and boot-only setup are not valid module exports.
rows=[
("drivers/platform/tegra/panel-simulator.c","77c94b86c8e49043e5eabb3d8c4896855c0603d5","0ffe2a649bd88fef240f0b5600021b8231c28fb5","panel_sim"),
("drivers/video/tegra/dc/panel/panel-j-1440-810-5-8.c","7c06702a2e482727a540fff149d1eefbe9d08ddd","4ce9fcaa5a3523769cd1c97ea97e7e12f6e1ddbe","dsi_j_1440_810_5_8"),
("drivers/video/tegra/dc/panel/panel-j-720p-5.c","17037114ae993a3b180f1584b7dfb739cf11dd99","ac668c4acf456bebdbb481198c8d0d59c9a65de1","dsi_j_720p_5"),
("drivers/video/tegra/dc/panel/panel-l-720p-5-loki.c","60f2d54a5a903b92db83dc13fc209825bb42aa03","00c0b7969f2540dd59707a082df04fadce230b26","dsi_l_720p_5_loki"),
("drivers/video/tegra/nvmap/nvmap_init.c","6f769347acd9caa5d4325e7f6c3edb5763716ac7","86fc2b38b5039585deeffda30e9f53af4ca0576d","nvmap_co_setup"),
("drivers/video/tegra/nvmap/nv2/nvmap_init.c","e744bef9cfa9d12036527e48cfc99ab253f9a425","1d6a089e3c3be153dfb8b061d1fecb595a740e60","nvmap_co_setup"),
]
for path,before,after,sym in rows:
    edit(nv,path,before,after,"EXPORT_SYMBOL("+sym+");\n","")
edit(nv,"sound/pci/hda/hda_tegra.c","5f8508d69d31146ba084002570c2e7827035f35e","77b60231a5f29c183c030bca9c8d05aa72236d08","\terr = hda_tegra_init_chip(chip, pdev);\n","\tif (irq_id < 0)\n\t\treturn irq_id;\n\n\terr = hda_tegra_init_chip(chip, pdev);\n")
