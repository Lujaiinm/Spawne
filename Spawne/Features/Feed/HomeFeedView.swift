//
//  HomeFeedView.swift
//  Spawne
//
//  Created by Lujain Saleh on 29/11/2026.
//

import SwiftUI

struct HomeFeedView: View {
    @State private var showCreatePost = false

    private let backgroundColor = Color(
        red: 14/255,
        green: 14/255,
        blue: 20/255
    )

    private let purpleColor = Color(
        red: 108/255,
        green: 43/255,
        blue: 217/255
    )

    var body: some View {
        NavigationStack {
            ZStack {
                backgroundColor
                    .ignoresSafeArea()

                VStack(spacing: 20) {

                    HStack {
                        Text("Spawne")
                            .font(.largeTitle.bold())
                            .foregroundColor(.white)

                        Spacer()

                        Image(systemName: "bell")
                            .font(.title2)
                            .foregroundColor(.white)
                    }

                    Button {
                        showCreatePost = true
                    } label: {
                        HStack {
                            Image(systemName: "plus.circle.fill")

                            Text("Create a post")
                                .fontWeight(.semibold)

                            Spacer()

                            Image(systemName: "arrow.right")
                        }
                        .foregroundColor(.white)
                        .padding()
                        .background(purpleColor)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    }

                    VStack(spacing: 12) {
                        Image(systemName: "newspaper")
                            .font(.system(size: 40))
                            .foregroundColor(.gray)

                        Text("Your feed is empty")
                            .font(.headline)
                            .foregroundColor(.white)

                        Text("Share your gaming moments with the community.")
                            .font(.subheadline)
                            .foregroundColor(.gray)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 70)

                    Spacer()
                }
                .padding()
            }
            .sheet(isPresented: $showCreatePost) {
                CreatePostView()
            }
        }
    }
}

#Preview {
    HomeFeedView()
        .preferredColorScheme(.dark)
}
