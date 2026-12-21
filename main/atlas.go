components {
  id: "ui"
  component: "/main/atlas.gui"
  position {
    x: 0.0
    y: 0.0
    z: 0.0
  }
  rotation {
    x: 0.0
    y: 0.0
    z: 0.0
    w: 1.0
  }
}
components {
  id: "world"
  component: "/main/world.script"
}
components {
  id: "world_mesh"
  component: "/main/world.mesh"
}
embedded_components {
  id: "tap"
  type: "sound"
  data: "sound: \"/audio/tap.wav\"\n"
  "group: \"interface\"\n"
  "gain: 0.32\n"
  ""
}
embedded_components {
  id: "path"
  type: "sound"
  data: "sound: \"/audio/path.wav\"\n"
  "group: \"interface\"\n"
  "gain: 0.40\n"
  ""
}
embedded_components {
  id: "surprise"
  type: "sound"
  data: "sound: \"/audio/surprise.wav\"\n"
  "group: \"interface\"\n"
  "gain: 0.35\n"
  ""
}

