# Penjelasan Arsitektur & Algoritma A* (A-Star) — Aplikasi `ridingTime`

Dokumen ini menjelaskan cara kerja aplikasi **ridingTime**, integrasi peta geografis asli wilayah **Kota Serang & Kabupaten Serang**, konsep **Start State** dan **Goal State**, perhitungan algoritma **A\* (A-Star)** dengan rumus jarak **Haversine**, serta contoh nyata penelusuran jalur dari satu wilayah di Serang menuju Goal State-nya.

---

## 1. Gambaran Umum & Arsitektur Aplikasi

**ridingTime** adalah aplikasi navigasi dan simulasi pengendara motor berbasis Flutter (Web Chrome & Android APK) yang memvisualisasikan pencarian rute optimal menggunakan **Algoritma A\* (A-Star)** secara langsung di atas peta asli wilayah Kota Serang dan Kabupaten Serang.

### Komponen Utama Aplikasi
| Komponen | File Utama | Fungsi |
| :--- | :--- | :--- |
| **Peta Asli Real-Time** | `lib/widgets/map/road_map_canvas.dart` | Menampilkan peta interaktif menggunakan `flutter_map` dan `latlong2` dengan ubin CartoDB Light/Dark (gratis tanpa API Key) dan `ColorFiltered` yang menyatu dengan tema aplikasi (`AppTheme`). |
| **Graf Jalan Serang** | `lib/engine/map_generator.dart`, `lib/models/road_network.dart` | Memetakan 57 simpul persimpangan nyata, 105+ ruas jalan raya (bebas tol) dengan titik lengkung geografis (`shapePoints`), serta 24 titik **Goal State** di Kota & Kab. Serang. |
| **Mesin A\* Haversine** | `lib/engine/astar_pathfinder.dart`, `lib/engine/min_heap.dart` | Menjalankan algoritma A\* berbobot lalu lintas menggunakan priority queue (`MinHeap`) dan rumus jarak **Haversine (km)** untuk `g(n)` dan `h(n)`. |
| **Graf Dinamis & Rumus** | `lib/engine/dynamic_astar_graph.dart`, `lib/widgets/dashboard/astar_formula_panel.dart` | Menampilkan evaluasi A\* langkah demi langkah beserta Tabel Open List yang berubah otomatis sesuai Goal State aktif. |
| **Modal Penjelasan A\*** | `lib/widgets/dashboard/astar_explanation_sheet.dart` | Panel interaktif di dalam aplikasi yang merinci Start State, Goal State, perbandingan node yang dicek vs jalur optimal, dan tabel langkah evaluasi rute aktif. |
| **Pengendali Navigasi & Simulasi Rider** | `lib/controllers/navigation_controller.dart` | Mengatur 5 tab menu (Beranda, Cari, Peta A\*, Riwayat, Settings), mode bersih/edit hambatan jalan, riwayat permanen lintas sesi, dan simulasi gerak motor 60fps di sepanjang polyline A\*. |

---

## 2. Pembatasan Wilayah Peta Kota Serang & Kabupaten Serang

Aplikasi membatasi ruang kamera peta secara ketat khusus untuk wilayah **Kota Serang dan Kabupaten Serang, Banten** menggunakan `CameraConstraint.contain`:

- **Titik Pusat Awal (Default Start State)**: Alun-Alun Kota Serang (`LatLng(-6.1174, 106.1537)`)
- **Zoom Awal / Min / Maks**: `13.5` / `10.5` / `18.5`
- **Batas Koordinat (`LatLngBounds`)**:
  - Barat Daya (*South-West*): `LatLng(-6.35, 105.82)`
  - Timur Laut (*North-East*): `LatLng(-5.90, 106.45)`
- **Ubin Peta Real-Time Detail (Gratis tanpa API Key & tanpa watermark)**:
  - **Light Mode**: OpenStreetMap Standard (`https://tile.openstreetmap.org/{z}/{x}/{y}.png`) dengan fallback CartoDB Voyager retina (`https://basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}@2x.png`) tanpa lapisan buram agar jalan utama, jalan kecil, sungai, taman, RSUD, pasar, kampus, dan alun-alun tampak tajam.
  - **Dark Mode**: CartoDB Dark Matter retina (`https://basemaps.cartocdn.com/dark_all/{z}/{x}/{y}@2x.png`) yang disinkronkan otomatis dengan `AnimatedThemeToggleButton`.
- **Geometri Jalur Nyata**: Urutan simpul hasil A\* diubah menjadi geometri jalan melengkung nyata melalui **OSRM Public Routing API** (`router.project-osrm.org`), dengan fallback kurva halus **Catmull-Rom Spline** jika perangkat offline.
- **Default Hambatan Jalan Nonaktif**: Seluruh ruas jalan dimulai dalam kondisi lancar (0 blokade aktif saat buka aplikasi / reset); hambatan jalan hanya muncul apabila pengguna menambahkannya secara manual lewat Mode Edit Hambatan.

### Daftar Sebagian Wilayah & Titik Goal State Nyata
- **Kota Serang**: Alun-Alun Kota Serang, Stasiun Serang, Pasar Induk Rau, Ciceri (Mall of Serang), Terminal Pakupatan, Cipocok Jaya, Taktakan, Kasemen & Banten Lama, Walantaka, Curug (KP3B Banten), UIN SMH Banten, UNSERA Drangong, SMAN 1 Kota Serang, SMKN 1 Kota Serang, RSUD dr. Dradjat Prawiranegara.
- **Kabupaten Serang**: Ciruas, Kragilan, Cikande, Kramatwatu, Bojonegara, Pantai Anyer, Baros, Petir, Pamarayan, UNTIRTA Sindangsari (Pabuaran), Waringinkurung, Mancak, Gunungsari, Padarincang, Cinangka, Pontang, Tirtayasa, Tanara, Kibin, Stasiun Cikeusal.

---

## 3. Konsep Start State, Goal State & Rumus Algoritma A*

Dalam pemodelan kecerdasan buatan (*informed search*), pencarian rute pada `ridingTime` didefinisikan sebagai berikut:

1. **State Space (Ruang Keadaan)**: Seluruh simpul persimpangan dan wilayah pada graf jaringan jalan Kota & Kabupaten Serang (`57 simpul` dan `105+ ruas jalan`).
2. **Start State (`S`)**: Posisi awal pengendara motor (default: **Alun-Alun Kota Serang**, `-6.1174, 106.1537`, atau posisi terakhir setelah menyelesaikan perjalanan).
3. **Goal State (`G`)**: Lokasi tujuan akhir yang dipilih pengguna melalui daftar Goal State, halaman Cari, atau sentuhan langsung pada peta Serang (misalnya **Ciruas**, **Kramatwatu**, atau **Pantai Anyer**).
4. **Open List**: Antrean prioritas (*Min-Heap*) berisi kandidat simpul wilayah yang sudah ditemukan tetapi belum diekspansi, diurutkan dari nilai `f(n)` terkecil.
5. **Closed List**: Himpunan simpul wilayah yang sudah selesai dievaluasi sehingga tidak diproses ulang.

### Fungsi Evaluasi A*
$$f(n) = g(n) + h(n)$$

- **`g(n)` (Biaya Aktual dari Start State ke Simpul `n`)**:
  Akumulasi jarak jalan nyata (dihitung dengan rumus **Haversine** di sepanjang titik lengkung jalan) dikalikan faktor bobot kelas jalan dan kepadatan lalu lintas:
  - Kelas jalan: Arteri (`0.85`), Protokol (`1.00`), Sekunder (`1.18`)
  - Lalu lintas: Lancar (`1.00`), Sedang (`1.65`), Padat (`3.10`), Ditutup (`∞` / tidak dapat dilewati)
- **`h(n)` (Nilai Heuristik dari Simpul `n` ke Goal State)**:
  Estimasi jarak garis lurus permukaan bumi antara koordinat `LatLng` simpul `n` dan Goal State menggunakan rumus **Haversine (km)** dikalikan pengali biaya minimum (`0.85`) agar bersifat **admissible** (tidak pernah melebihi biaya sebenarnya, menjamin hasil optimal):

$$a = \sin^2\left(\frac{\Delta\phi}{2}\right) + \cos(\phi_1)\cos(\phi_2)\sin^2\left(\frac{\Delta\lambda}{2}\right)$$

$$d_{\text{Haversine}} = 2R \cdot \operatorname{atan2}\left(\sqrt{a},\ \sqrt{1-a}\right), \quad R = 6371\text{ km}$$

---

## 4. Langkah-Langkah Pencarian Algoritma A* di `ridingTime`

1. **Inisialisasi**:
   - Masukkan **Start State (`S`)** ke dalam **Open List** dengan `g(S) = 0`, `h(S) = haversine(S, G) × minMultiplier`, dan `f(S) = h(S)`.
   - Kosongkan **Closed List**.
2. **Pemilihan Simpul Terbaik**:
   - Ambil simpul `current` dari **Open List** yang memiliki nilai **`f(n)` paling kecil** (menggunakan `MinHeap` berkinerja $O(\log V)$).
   - Pindahkan `current` ke **Closed List**.
3. **Pemeriksaan Goal State**:
   - Jika `current == Goal State (G)`, pencarian berhenti dan jalur optimal telah ditemukan.
4. **Ekspansi Tetangga**:
   - Periksa seluruh ruas jalan yang terhubung ke `current` dan tidak berstatus `blocked`.
   - Untuk setiap simpul tetangga `neighbor` yang belum ada di **Closed List**, hitung `tentativeG = g(current) + distanceKm(edge) × costMultiplier(edge)`.
   - Jika `tentativeG < g(neighbor)`, perbarui parent (`cameFrom`), hitung `h(neighbor)` dengan Haversine, hitung `f(neighbor) = tentativeG + h(neighbor)`, lalu masukkan ke **Open List**.
5. **Rekonstruksi Jalur & Simulasi Rider**:
   - Telusuri balik `cameFrom` dari **Goal State** menuju **Start State** untuk menyusun polyline geografis jalan raya, instruksi *turn-by-turn*, rute alternatif pembanding, lalu jalankan simulasi motor 60fps di atas peta `FlutterMap`.

---

## 5. Contoh Nyata Penelusuran Jalur di Wilayah Serang

### Contoh 1: Start State **Alun-Alun Kota Serang** → Goal State **Ciruas** (Mode Bersih / Lancar)

- **Start State**: Alun-Alun Kota Serang (`-6.1174, 106.1537`)
- **Goal State**: Ciruas (`-6.1070, 106.2355`)
- **Jarak Lurus Haversine**: `9.13 km` (heuristik awal terskala `h = 7.76 km`)

#### Tabel Langkah Evaluasi A* (Simpul yang Dicek dari Start State ke Goal State)
| Langkah | Wilayah / Simpul Dievaluasi | Ruas Jalan Dilalui | `g(n)` (km) | `h(n)` (km) | `f(n)` (km) | Status |
| :---: | :--- | :--- | :---: | :---: | :---: | :--- |
| 1 | **Alun-Alun Kota Serang** | *(Start State)* | 0.00 | 7.76 | 7.76 | **Start State** |
| 2 | Stasiun Serang | Jl. Veteran - Jl. Ki Mas Jong | 0.34 | 7.47 | 7.81 | Dicek (Cabang Utara) |
| 3 | **SMAN 1 Kota Serang** | Jl. Jenderal Ahmad Yani Timur | 0.81 | 7.11 | 7.92 | **Jalur Optimal** |
| 4 | Pasar Induk Rau | Jl. Maulana Hasanuddin | 1.75 | 6.38 | 8.13 | Dicek (Cabang Utara) |
| 5 | **Ciceri (Mall of Serang)** | Jl. Jenderal Sudirman Serang | 2.82 | 5.13 | 7.95 | **Jalur Optimal** |
| 6 | Simpang Kaligandu | Jl. Raya Kaligandu | 2.95 | 5.56 | 8.51 | Dicek (Alternatif) |
| 7 | **Terminal Pakupatan** | Jl. Jenderal Sudirman - Pakupatan | 4.16 | 3.95 | 8.11 | **Jalur Optimal** |
| 8 | **Simpang Kalodran** | Jl. Raya Serang - Jakarta (Kalodran) | 5.89 | 2.55 | 8.44 | **Jalur Optimal** |
| 9 | **Ciruas** | Jl. Raya Serang - Jakarta (Ciruas) | 8.45 | 0.00 | 8.45 | **Goal State Tercapai** |

- **Perbandingan Hasil**:
  - **Jalur Optimal Terpilih**: `Alun-Alun Kota Serang → SMAN 1 Kota Serang → Ciceri → Terminal Pakupatan → Simpang Kalodran → Ciruas` (jarak fisik ~`9.80 km`, estimasi ~`11–13 mnt`).
  - **Node yang Dicek Tetapi Tidak Dipilih**: `Stasiun Serang`, `Pasar Induk Rau`, `Simpang Kaligandu` (cabang utara bernilai `f(n)` lebih besar karena jalan protokol memiliki faktor bobot lebih tinggi daripada jalan arteri *Jl. Jenderal Sudirman – Jl. Raya Serang - Jakarta*), sedangkan cabang barat seperti `Simpang Kepandean` dan selatan seperti `RSUD dr. Dradjat` langsung tersisih karena nilai heuristik Haversine `h(n)` menjauhi Ciruas.

---

### Contoh 2: Start State **Alun-Alun Kota Serang** → Goal State **Kramatwatu**

- **Start State**: Alun-Alun Kota Serang (`-6.1174, 106.1537`)
- **Goal State**: Kramatwatu (`-6.0490, 106.1158`)
- **Jalur Optimal Terpilih**: `Alun-Alun Kota Serang → Simpang Kepandean → UNSERA (Taman Drangong) → Simpang Serdang → Kramatwatu` (melalui *Jl. Jenderal Ahmad Yani* & *Jl. Raya Serang - Cilegon*).
- **Cabang Pembanding yang Dicek**: `Taktakan` (barat), `Simpang Lopang` & `Simpang Tasikardi` (utara). Jika ruas *Jl. Raya Serang - Cilegon* diberi hambatan padat/ditutup lewat tombol **Mode Edit Hambatan**, A\* otomatis mengalihkan rute melewati koridor **Taktakan** atau **Tasikardi / Kasemen**.

---

### Contoh 3: Start State **Alun-Alun Kota Serang** → Goal State **Pantai Anyer**

- **Start State**: Alun-Alun Kota Serang (`-6.1174, 106.1537`)
- **Goal State**: Pantai Anyer (`-6.0650, 105.9180`)
- **Jarak Lurus Haversine**: `26.72 km`
- **Tiga Koridor yang Dibandingkan A\***:
  1. **Koridor Tengah (Pegunungan)**: `Alun-Alun → Kepandean → UNSERA → Taktakan → Waringinkurung → Mancak → Pantai Anyer`
  2. **Koridor Utara (Arteri Lingkar)**: `Alun-Alun → Kepandean → UNSERA → Serdang → Kramatwatu → Simpang JLS Lingkar Selatan → Pantai Anyer`
  3. **Koridor Selatan (Palka)**: `Alun-Alun → RSDP → Sempu → Palima → UNTIRTA → Pabuaran → Ciomas → Padarincang → Cinangka → Pantai Anyer`
- A\* memilih koridor dengan total `f(n) = g(n) + h(n)` paling minimum sesuai kondisi lalu lintas aktif, sementara koridor lain yang jarak/hambatannya lebih besar hanya dievaluasi seperlunya lalu ditinggalkan.

---

## 6. Alur Demo Singkat untuk Presentasi

1. **Beranda**: Tunjukkan lokasi awal *Alun-Alun Kota Serang*, tombol **Penjelasan A\***, daftar **Goal State Populer Serang**, serta perpindahan **Tema Terang / Gelap** yang otomatis mengubah ubin peta.
2. **Peta Serang (Real-Time)**: Buka peta asli Kota & Kab. Serang, geser/zoom untuk menunjukkan pembatasan wilayah khusus Serang (`CameraConstraint.contain`), lalu ketuk Goal State **Ciruas**, **Kramatwatu**, atau **Pantai Anyer**.
3. **Visualisasi A\* & Simulasi Rider**: Amati gelombang eksplorasi cabang A\*, tekan **Mulai Perjalanan** untuk melihat simulasi motor bergerak mulus 60fps di atas jalan nyata, lalu aktifkan **Mode Edit Hambatan** untuk mendemonstrasikan pengalihan rute otomatis saat ruas jalan macet/ditutup.
4. **Penjelasan A\* & Graf Evaluasi**: Buka ikon buku **Penjelasan A\*** di sisi kanan peta (atau tab **Graf A\***) untuk menampilkan tabel evaluasi `g(n)`, `h(n)`, `f(n)` Haversine serta perbandingan wilayah yang dicek vs jalur optimal terpilih.
