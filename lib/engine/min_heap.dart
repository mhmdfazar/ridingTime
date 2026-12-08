/// Implementasi struktur data Binary Min-Heap berkinerja tinggi O(log n)
/// untuk priority queue Open List pada mesin pencarian jalur A*.
class MinHeap<T> {
  MinHeap(this._compare);

  final int Function(T a, T b) _compare;
  final List<T> _items = <T>[];

  bool get isEmpty => _items.isEmpty;
  bool get isNotEmpty => _items.isNotEmpty;
  int get length => _items.length;

  /// Mengintip elemen dengan prioritas terkecil tanpa menghapusnya.
  T get peek {
    if (_items.isEmpty) {
      throw StateError('Cannot peek an empty MinHeap.');
    }
    return _items.first;
  }

  /// Menambahkan elemen baru ke dalam heap dan menjaga properti min-heap.
  void push(T item) {
    _items.add(item);
    _siftUp(_items.length - 1);
  }

  /// Mengambil dan menghapus elemen dengan prioritas terkecil.
  T pop() {
    if (_items.isEmpty) {
      throw StateError('Cannot pop from an empty MinHeap.');
    }
    final top = _items.first;
    final last = _items.removeLast();
    if (_items.isNotEmpty) {
      _items[0] = last;
      _siftDown(0);
    }
    return top;
  }

  void _siftUp(int index) {
    var current = index;
    while (current > 0) {
      final parent = (current - 1) >> 1;
      if (_compare(_items[current], _items[parent]) < 0) {
        _swap(current, parent);
        current = parent;
      } else {
        break;
      }
    }
  }

  void _siftDown(int index) {
    var current = index;
    final count = _items.length;
    while (true) {
      final left = (current << 1) + 1;
      final right = left + 1;
      var smallest = current;

      if (left < count && _compare(_items[left], _items[smallest]) < 0) {
        smallest = left;
      }
      if (right < count && _compare(_items[right], _items[smallest]) < 0) {
        smallest = right;
      }
      if (smallest == current) break;
      _swap(current, smallest);
      current = smallest;
    }
  }

  void _swap(int i, int j) {
    final tmp = _items[i];
    _items[i] = _items[j];
    _items[j] = tmp;
  }
}
