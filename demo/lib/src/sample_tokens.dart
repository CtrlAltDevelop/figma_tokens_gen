/// The token export the playground opens with.
///
/// A trimmed version of `example/tokens/`: a primitive layer, a semantic layer
/// aliasing it, one nested group, one translucent colour and one non-colour
/// token, so every rule the parser applies is visible straight away.
const String sampleTokens = r'''
{
  "primary": {
    "main": { "$value": { "hex": "#3B5BFF" }, "$type": "color" },
    "dark": { "$value": "#2440CC", "$type": "color" },
    "light": { "$value": "#8FA3FF", "$type": "color" },
    "extraLight": { "$value": "#E4E9FF", "$type": "color" }
  },
  "background": {
    "bg": { "$value": "#FFFFFF", "$type": "color" },
    "paper": { "$value": "#F7F8FA", "$type": "color" },
    "overlay": { "$value": { "hex": "#0A0C12", "a": 0.6 }, "$type": "color" }
  },
  "text": {
    "primary": { "$value": "#0A0C12", "$type": "color" },
    "secondary": { "$value": "rgb(58 63 76)", "$type": "color" },
    "soft": { "$value": "hsl(220, 9%, 46%)", "$type": "color" }
  },
  "status": {
    "success": { "$value": "#12B76A", "$type": "color" },
    "error": { "$value": "#F04438", "$type": "color" },
    "warning": { "$value": "#F79009", "$type": "color" }
  },
  "action": {
    "primary": {
      "rest": { "$value": "{primary.main}", "$type": "color" },
      "hover": { "$value": "{primary.dark}", "$type": "color" }
    },
    "danger": { "$value": "{status.error}", "$type": "color" }
  },
  "spacing": {
    "sm": { "$value": 4, "$type": "dimension" }
  }
}
''';
