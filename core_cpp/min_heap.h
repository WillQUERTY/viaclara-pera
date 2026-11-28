#pragma once
#include <cstddef>
#include <functional>
#include <stdexcept>
#include <utility>
#include <vector>

namespace pera {

// Manual binary min-heap implementation (no std::priority_queue dependency).
template <typename T, typename Compare = std::less<T>>
class MinHeap {
public:
    explicit MinHeap(Compare comp = Compare{}) : comp_(std::move(comp)) {}

    [[nodiscard]] bool empty() const noexcept { return data_.empty(); }
    [[nodiscard]] std::size_t size() const noexcept { return data_.size(); }

    void reserve(std::size_t capacity) { data_.reserve(capacity); }
    void clear() noexcept { data_.clear(); }

    [[nodiscard]] const T& top() const {
        if (data_.empty()) throw std::out_of_range("MinHeap is empty");
        return data_.front();
    }

    void push(const T& value) {
        data_.push_back(value);
        sift_up(data_.size() - 1);
    }

    void push(T&& value) {
        data_.push_back(std::move(value));
        sift_up(data_.size() - 1);
    }

    template <typename... Args>
    void emplace(Args&&... args) {
        data_.emplace_back(std::forward<Args>(args)...);
        sift_up(data_.size() - 1);
    }

    void pop() {
        if (data_.empty()) throw std::out_of_range("MinHeap is empty");
        if (data_.size() > 1) {
            data_.front() = std::move(data_.back());
            data_.pop_back();
            sift_down(0);
        } else {
            data_.pop_back();
        }
    }

private:
    std::vector<T> data_;
    Compare comp_;

    void sift_up(std::size_t idx) {
        while (idx > 0) {
            const std::size_t parent = (idx - 1) / 2;
            if (comp_(data_[idx], data_[parent])) {
                std::swap(data_[idx], data_[parent]);
                idx = parent;
            } else {
                break;
            }
        }
    }

    void sift_down(std::size_t idx) {
        const std::size_t n = data_.size();
        while (true) {
            const std::size_t left = 2 * idx + 1;
            const std::size_t right = left + 1;
            std::size_t smallest = idx;
            if (left < n && comp_(data_[left], data_[smallest])) smallest = left;
            if (right < n && comp_(data_[right], data_[smallest])) smallest = right;
            if (smallest == idx) break;
            std::swap(data_[idx], data_[smallest]);
            idx = smallest;
        }
    }
};

}  // namespace pera
