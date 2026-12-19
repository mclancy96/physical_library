FactoryBot.define do
  factory :member do
    sequence(:name) { |n| "Member #{n}" }
    sequence(:email) { |n| "member#{n}@example.com" }
    password { "password123" }
    trait(:admin) { admin { true } }
  end

  factory :book do
    sequence(:title) { |n| "Book #{n}" }
    page_count { 200 }
  end
end
