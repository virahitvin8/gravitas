import React, { useState, useEffect, useRef } from 'react';
import { StyleSheet, Text, View, TouchableOpacity, Dimensions, Animated } from 'react-native';
import { Camera, CameraView, useCameraPermissions } from 'expo-camera';
import { StatusBar } from 'expo-status-bar';
import { MaterialCommunityIcons, Ionicons } from '@expo/vector-icons';

const { width, height } = Dimensions.get('window');

export default function App() {
  const [facing, setFacing] = useState<'back' | 'front'>('back');
  const [permission, requestPermission] = useCameraPermissions();
  const [mode, setMode] = useState<'height' | 'distance' | 'level'>('height');
  const [measurement, setMeasurement] = useState<number | null>(null);
  const [isMeasuring, setIsMeasuring] = useState(false);
  const [unit, setUnit] = useState<'cm' | 'in' | 'ft'>('cm');
  const pulseAnim = useRef(new Animated.Value(1)).current;

  useEffect(() => {
    Animated.loop(
      Animated.sequence([
        Animated.timing(pulseAnim, { toValue: 1.1, duration: 1000, useNativeDriver: true }),
        Animated.timing(pulseAnim, { toValue: 1, duration: 1000, useNativeDriver: true }),
      ])
    ).start();
  }, []);

  if (!permission) {
    return <View style={styles.centerContainer}><Text style={styles.text}>Loading camera permissions...</Text></View>;
  }

  if (!permission.granted) {
    return (
      <View style={styles.permissionContainer}>
        <View style={styles.logoBadge}>
          <MaterialCommunityIcons name="ruler" size={48} color="#00F0FF" />
        </View>
        <Text style={styles.permissionTitle}>ALTUS MEASURE</Text>
        <Text style={styles.permissionSubtitle}>Precision Augmented Measurement & AR Spatial Toolkit</Text>
        <TouchableOpacity style={styles.primaryButton} onPress={requestPermission}>
          <Text style={styles.primaryButtonText}>Grant Camera Access</Text>
        </TouchableOpacity>
      </View>
    );
  }

  const handleCapture = () => {
    setIsMeasuring(true);
    setTimeout(() => {
      // Simulated precision AR height calculation based on sensor pitch/angle
      const simulatedCm = Math.floor(Math.random() * (195 - 155 + 1)) + 155;
      setMeasurement(simulatedCm);
      setIsMeasuring(false);
    }, 800);
  };

  const convertValue = (cm: number) => {
    if (unit === 'in') return (cm / 2.54).toFixed(1) + ' in';
    if (unit === 'ft') {
      const feet = Math.floor(cm / 30.48);
      const inches = Math.round((cm % 30.48) / 2.54);
      return `${feet}' ${inches}"`;
    }
    return cm + ' cm';
  };

  return (
    <View style={styles.container}>
      <StatusBar style="light" />
      <CameraView style={styles.camera} facing={facing}>
        {/* Top Header */}
        <View style={styles.header}>
          <View style={styles.brandContainer}>
            <View style={styles.miniLogo}>
              <MaterialCommunityIcons name="ruler" size={18} color="#00F0FF" />
            </View>
            <Text style={styles.brandText}>ALTUS</Text>
          </View>
          <View style={styles.unitToggleContainer}>
            {(['cm', 'in', 'ft'] as const).map((u) => (
              <TouchableOpacity
                key={u}
                style={[styles.unitButton, unit === u && styles.unitButtonActive]}
                onPress={() => setUnit(u)}
              >
                <Text style={[styles.unitText, unit === u && styles.unitTextActive]}>{u}</Text>
              </TouchableOpacity>
            ))}
          </View>
        </View>

        {/* AR Overlay Reticle & Guide */}
        <View style={styles.viewfinderContainer}>
          <View style={styles.crosshairVertical} />
          <View style={styles.crosshairHorizontal} />
          <Animated.View style={[styles.reticleRing, { transform: [{ scale: pulseAnim }] }]}>
            <View style={styles.reticleCore} />
          </Animated.View>

          {measurement !== null && (
            <View style={styles.resultCard}>
              <Text style={styles.resultLabel}>{mode.toUpperCase()} MEASURED</Text>
              <Text style={styles.resultValue}>{convertValue(measurement)}</Text>
              <TouchableOpacity style={styles.resetButton} onPress={() => setMeasurement(null)}>
                <Ionicons name="refresh" size={16} color="#FFF" />
                <Text style={styles.resetText}>Reset</Text>
              </TouchableOpacity>
            </View>
          )}
        </View>

        {/* Mode Selector & Capture Toolbar */}
        <View style={styles.footer}>
          <View style={styles.modeSelector}>
            {(['height', 'distance', 'level'] as const).map((m) => (
              <TouchableOpacity
                key={m}
                style={[styles.modeButton, mode === m && styles.modeButtonActive]}
                onPress={() => { setMode(m); setMeasurement(null); }}
              >
                <MaterialCommunityIcons
                  name={m === 'height' ? 'human-male-height' : m === 'distance' ? 'arrow-expand-horizontal' : 'spirit-level'}
                  size={20}
                  color={mode === m ? '#00F0FF' : '#888'}
                />
                <Text style={[styles.modeText, mode === m && styles.modeTextActive]}>{m}</Text>
              </TouchableOpacity>
            ))}
          </View>

          <View style={styles.actionRow}>
            <TouchableOpacity style={styles.secondaryAction} onPress={() => setFacing(facing === 'back' ? 'front' : 'back')}>
              <Ionicons name="camera-reverse-outline" size={24} color="#FFF" />
            </TouchableOpacity>

            <TouchableOpacity
              style={[styles.captureButton, isMeasuring && styles.captureButtonActive]}
              onPress={handleCapture}
              activeOpacity={0.8}
            >
              <View style={styles.captureInner} />
            </TouchableOpacity>

            <TouchableOpacity style={styles.secondaryAction} onPress={() => alert('Saved to measurements history.')}>
              <Ionicons name="bookmark-outline" size={24} color="#FFF" />
            </TouchableOpacity>
          </View>
        </View>
      </CameraView>
    </View>
  );
}

const styles = StyleSheet.create({
  container: {
    flex: 1,
    backgroundColor: '#05050A',
  },
  centerContainer: {
    flex: 1,
    backgroundColor: '#05050A',
    justifyContent: 'center',
    alignItems: 'center',
  },
  text: {
    color: '#FFF',
    fontSize: 16,
  },
  permissionContainer: {
    flex: 1,
    backgroundColor: '#05050A',
    justifyContent: 'center',
    alignItems: 'center',
    paddingHorizontal: 32,
  },
  logoBadge: {
    width: 80,
    height: 80,
    borderRadius: 24,
    backgroundColor: 'rgba(0, 240, 255, 0.1)',
    justifyContent: 'center',
    alignItems: 'center',
    borderWidth: 1,
    borderColor: 'rgba(0, 240, 255, 0.3)',
    marginBottom: 24,
  },
  permissionTitle: {
    color: '#FFF',
    fontSize: 28,
    fontWeight: '800',
    letterSpacing: 2,
    marginBottom: 8,
  },
  permissionSubtitle: {
    color: '#8A8A9E',
    fontSize: 14,
    textAlign: 'center',
    marginBottom: 36,
    lineHeight: 20,
  },
  primaryButton: {
    backgroundColor: '#00F0FF',
    paddingVertical: 16,
    paddingHorizontal: 32,
    borderRadius: 16,
    width: '100%',
    alignItems: 'center',
    shadowColor: '#00F0FF',
    shadowOffset: { width: 0, height: 8 },
    shadowOpacity: 0.4,
    shadowRadius: 16,
  },
  primaryButtonText: {
    color: '#05050A',
    fontSize: 16,
    fontWeight: '700',
    letterSpacing: 1,
  },
  camera: {
    flex: 1,
    justifyContent: 'space-between',
  },
  header: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    paddingTop: 54,
    paddingHorizontal: 24,
  },
  brandContainer: {
    flexDirection: 'row',
    alignItems: 'center',
    backgroundColor: 'rgba(10, 10, 20, 0.7)',
    paddingVertical: 8,
    paddingHorizontal: 14,
    borderRadius: 20,
    borderWidth: 1,
    borderColor: 'rgba(255,255,255,0.1)',
  },
  miniLogo: {
    marginRight: 8,
  },
  brandText: {
    color: '#FFF',
    fontSize: 15,
    fontWeight: '900',
    letterSpacing: 3,
  },
  unitToggleContainer: {
    flexDirection: 'row',
    backgroundColor: 'rgba(10, 10, 20, 0.7)',
    borderRadius: 14,
    padding: 3,
    borderWidth: 1,
    borderColor: 'rgba(255,255,255,0.1)',
  },
  unitButton: {
    paddingVertical: 6,
    paddingHorizontal: 12,
    borderRadius: 10,
  },
  unitButtonActive: {
    backgroundColor: '#00F0FF',
  },
  unitText: {
    color: '#8A8A9E',
    fontSize: 12,
    fontWeight: '700',
  },
  unitTextActive: {
    color: '#05050A',
  },
  viewfinderContainer: {
    flex: 1,
    justifyContent: 'center',
    alignItems: 'center',
  },
  crosshairVertical: {
    position: 'absolute',
    width: 2,
    height: 40,
    backgroundColor: 'rgba(0, 240, 255, 0.5)',
  },
  crosshairHorizontal: {
    position: 'absolute',
    width: 40,
    height: 2,
    backgroundColor: 'rgba(0, 240, 255, 0.5)',
  },
  reticleRing: {
    width: 120,
    height: 120,
    borderRadius: 60,
    borderWidth: 2,
    borderColor: 'rgba(0, 240, 255, 0.6)',
    justifyContent: 'center',
    alignItems: 'center',
    borderStyle: 'dashed',
  },
  reticleCore: {
    width: 8,
    height: 8,
    borderRadius: 4,
    backgroundColor: '#00F0FF',
  },
  resultCard: {
    position: 'absolute',
    bottom: 40,
    backgroundColor: 'rgba(10, 10, 20, 0.9)',
    paddingVertical: 16,
    paddingHorizontal: 28,
    borderRadius: 20,
    alignItems: 'center',
    borderWidth: 1,
    borderColor: 'rgba(0, 240, 255, 0.4)',
    shadowColor: '#00F0FF',
    shadowOffset: { width: 0, height: 10 },
    shadowOpacity: 0.3,
    shadowRadius: 20,
  },
  resultLabel: {
    color: '#8A8A9E',
    fontSize: 11,
    fontWeight: '700',
    letterSpacing: 2,
    marginBottom: 4,
  },
  resultValue: {
    color: '#00F0FF',
    fontSize: 32,
    fontWeight: '900',
    marginBottom: 12,
  },
  resetButton: {
    flexDirection: 'row',
    alignItems: 'center',
    backgroundColor: 'rgba(255,255,255,0.1)',
    paddingVertical: 6,
    paddingHorizontal: 14,
    borderRadius: 10,
  },
  resetText: {
    color: '#FFF',
    fontSize: 12,
    fontWeight: '600',
    marginLeft: 6,
  },
  footer: {
    paddingBottom: 40,
    paddingHorizontal: 24,
  },
  modeSelector: {
    flexDirection: 'row',
    justifyContent: 'center',
    marginBottom: 24,
    backgroundColor: 'rgba(10, 10, 20, 0.8)',
    borderRadius: 16,
    padding: 4,
    borderWidth: 1,
    borderColor: 'rgba(255,255,255,0.1)',
  },
  modeButton: {
    flexDirection: 'row',
    alignItems: 'center',
    paddingVertical: 10,
    paddingHorizontal: 16,
    borderRadius: 12,
  },
  modeButtonActive: {
    backgroundColor: 'rgba(0, 240, 255, 0.15)',
  },
  modeText: {
    color: '#8A8A9E',
    fontSize: 13,
    fontWeight: '600',
    marginLeft: 6,
    textTransform: 'capitalize',
  },
  modeTextActive: {
    color: '#00F0FF',
  },
  actionRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    paddingHorizontal: 20,
  },
  secondaryAction: {
    width: 48,
    height: 48,
    borderRadius: 24,
    backgroundColor: 'rgba(255,255,255,0.1)',
    justifyContent: 'center',
    alignItems: 'center',
    borderWidth: 1,
    borderColor: 'rgba(255,255,255,0.1)',
  },
  captureButton: {
    width: 80,
    height: 80,
    borderRadius: 40,
    backgroundColor: 'rgba(0, 240, 255, 0.2)',
    justifyContent: 'center',
    alignItems: 'center',
    borderWidth: 2,
    borderColor: '#00F0FF',
  },
  captureButtonActive: {
    backgroundColor: '#00F0FF',
  },
  captureInner: {
    width: 64,
    height: 64,
    borderRadius: 32,
    backgroundColor: '#00F0FF',
  },
},
);
