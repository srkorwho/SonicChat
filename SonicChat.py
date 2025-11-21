import numpy as np
import pyaudio
import time
import sys

FREQ_START = 17500.0
FREQ_ZERO  = 18000.0
FREQ_ONE   = 19000.0
FREQ_END   = 20000.0
SAMPLE_RATE = 44100
BAUD_RATE = 100   
SAMPLES_PER_BIT = int(SAMPLE_RATE / BAUD_RATE)

class SonicReceiver:
    def __init__(self):
        self.audio = pyaudio.PyAudio()
        
    def get_power(self, samples, freq):
        # Goertzel Algoritması
        N = len(samples)
        k = int(0.5 + (N * freq / SAMPLE_RATE))
        omega = (2.0 * np.pi * k) / N
        coeff = 2.0 * np.cos(omega)
        q1, q2 = 0.0, 0.0
        for x in samples:
            q0 = coeff * q1 - q2 + x
            q2 = q1
            q1 = q0
        return np.sqrt(q1**2 + q2**2 - q1*q2*coeff)

    def bits_to_text(self, bits):
        data = bytearray()
        for i in range(0, len(bits), 8):
            if i+8 <= len(bits):
                b = 0
                for j in range(8):
                   
                    b = (b << 1) | bits[i+j]
                data.append(b)
        try:
            return data.decode('utf-8', errors='ignore').strip()
        except: return ""

    def listen(self):
        stream = self.audio.open(format=pyaudio.paFloat32, channels=1, 
                               rate=SAMPLE_RATE, input=True, 
                               frames_per_buffer=1024)
        
       

        buffer = []
        recording = False
        silence_timer = 0
        
        try:
            while True:
                raw = stream.read(1024, exception_on_overflow=False)
                samples = np.frombuffer(raw, dtype=np.float32)
                
                if not recording:
                   
                    if self.get_power(samples, FREQ_START) > 5.0:
                        sys.stdout.write("\r[!] first step                    ")
                        sys.stdout.flush()
                        recording = True
                        buffer = [samples]
                        silence_timer = time.time()
                else:
                    buffer.append(samples)
                    if np.max(np.abs(samples)) > 0.01: 
                        silence_timer = time.time()
                    
                    # 1.5 sn sessizlik = Paket Bitti
                    if time.time() - silence_timer > 1.5:
                        sys.stdout.write("\r[+] second step   ")
                        full_audio = np.concatenate(buffer)
                        msg = self.decode_brute_force(full_audio)
                        
                        if msg and len(msg) > 0:
                            print(f"\n\n>>> DECRYPTED: \033[92m{msg}\033[0m") # Yeşil Renk
                            print("-" * 60 + "\n")
                        else:
                            print("\n[!] some error\n")
                            
                        recording = False
                        buffer = []
                        print("   listening ??...")

        except KeyboardInterrupt:
            print("\n\n[!] force closed")
        finally:
            stream.stop_stream()
            stream.close()
            self.audio.terminate()

    def decode_brute_force(self, audio):
        
        total_len = len(audio)
        
       
        max_p = 0
        peak_idx = 0
        search_limit = min(len(audio)-SAMPLES_PER_BIT, 6000)
        
        for i in range(0, search_limit, 50):
            p = self.get_power(audio[i:i+SAMPLES_PER_BIT], FREQ_START)
            if p > max_p:
                max_p = p
                peak_idx = i
        
        if max_p < 2.0: return None

       
        base_idx = peak_idx + int(SAMPLES_PER_BIT * 1.5)
        
        best_msg = ""
        best_score = -9999
        
       
        shifts = range(-200, 201, 10)
        
        for shift in shifts:
            curr = base_idx + shift
            bits = []
            
           
            while curr < total_len - SAMPLES_PER_BIT:
                chunk = audio[curr : curr+SAMPLES_PER_BIT]
                
                # END Sinyali Kontrolü
                if self.get_power(chunk, FREQ_END) > 3.0: break
                
                p0 = self.get_power(chunk, FREQ_ZERO)
                p1 = self.get_power(chunk, FREQ_ONE)
                
                bits.append(1 if p1 > p0 else 0)
                curr += SAMPLES_PER_BIT
            
            
            txt_normal = self.bits_to_text(bits)
            score_norm = self.score_text(txt_normal)
            
            if score_norm > best_score:
                best_score = score_norm
                best_msg = txt_normal
                
            
            bits_inv = [1-b for b in bits]
            txt_inv = self.bits_to_text(bits_inv)
            score_inv = self.score_text(txt_inv)
            
            if score_inv > best_score:
                best_score = score_inv
                best_msg = txt_inv

       
        return best_msg.strip() if len(best_msg) > 0 else None

    def score_text(self, text):
      
        if not text: return -9999
        score = 0
        valid_chars = 0
        for c in text:
            if c.isalnum() or c in " .,:;!?-_@$#()[]":
                score += 2
                valid_chars += 1
            elif c.isprintable():
                score += 1
            else:
                score -= 5 
        
      
        if len(text) > 0 and (valid_chars / len(text)) < 0.4:
            score -= 50
            
        return score

if __name__ == '__main__':
    try:
        rx = SonicReceiver()
        rx.listen()
    except Exception as e:
        print(f"HATA: {e}")