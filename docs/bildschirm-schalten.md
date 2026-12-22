# Bildschirm schalten

Einstellen unter „Displays“. Ohne MQTT und ohne Nachtruhe ist der Bildschirm immer an.

## MQTT

1. Unter „MQTT-Broker“ Adresse, Port, Benutzer und Passwort eintragen. Die Anmeldung wird beim Speichern geprüft. Der Benutzer darf derselbe sein wie bei anderen Geräten.
2. Beim Display „Per MQTT schalten“ einschalten.

| Einstellung | Bedeutung |
|---|---|
| Thema | hier hört FamilyHub zu, Vorgabe `familyhub/bildschirm` |
| Nachricht für an / aus | Vorgabe `1` und `0` |
| Ausschalten verzögern | Kommt in dieser Zeit wieder „an“, bleibt der Bildschirm an |
| Nach Neustart des Servers | an, aus oder letzter Zustand |

Den tatsächlichen Zustand meldet FamilyHub auf `<Thema>/status`, sich selbst auf `familyhub/status` (`online` oder `offline`).

## Mit Home Assistant und Bewegungsmelder

Entweder „In Home Assistant als Schalter anlegen“ einschalten, dann erscheint jedes Display von selbst als Schalter. Oder die Nachricht direkt senden:

```yaml
alias: Küchendisplay bei Bewegung
triggers:
  - trigger: state
    entity_id: binary_sensor.bewegung_kueche
    to: ["on", "off"]
actions:
  - action: mqtt.publish
    data:
      topic: familyhub/bildschirm
      payload: "{{ 1 if trigger.to_state.state == 'on' else 0 }}"
```

## Nachtruhe

In dieser Zeit bleibt der Bildschirm aus, auch wenn eine Nachricht „an“ kommt. Sie wirkt auch ohne MQTT.

## Was am Raspberry Pi geschaltet wird

| Auswahl | Wirkung |
|---|---|
| Fernseher per CEC und Bildsignal | schickt dem Fernseher über das HDMI-Kabel „ein“ bzw. „Standby“ und schaltet zusätzlich das Bildsignal |
| Nur Bildsignal | für Monitore ohne CEC, sie gehen dann meist selbst in den Ruhezustand |

CEC heißt je nach Hersteller anders, z. B. Anynet+ (Samsung), SimpLink (LG) oder Bravia Sync (Sony), und muss am Fernseher eingeschaltet sein. Probieren kannst du es auf dem Pi:

```
echo "pow 0" | cec-client -s -d 1       # Zustand abfragen
echo "standby 0" | cec-client -s -d 1   # ausschalten
echo "on 0" | cec-client -s -d 1        # einschalten
```

Im Browser bedeutet „aus“ ein schwarzes Bild.
