//
//  ProfileView.swift
//  Spawne
//
//  Created by Lujain Saleh on 29/11/2026.
//
import SwiftUI

struct ProfileView: View {
    @State private var dailyLimit = 3.0
    @State private var guardianEnabled = true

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

    private let mintColor = Color(
        red: 0,
        green: 245/255,
        blue: 212/255
    )

    var body: some View {
        ZStack {
            backgroundColor
                .ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {

                    Text("My Profile")
                        .font(.largeTitle.bold())
                        .foregroundColor(.white)

                    // Profile Information
                    VStack(spacing: 12) {
                        Image(systemName: "person.crop.circle.fill")
                            .font(.system(size: 85))
                            .foregroundColor(purpleColor)

                        Text("Your Username")
                            .font(.title2.bold())
                            .foregroundColor(.white)

                        Text("Gaming enthusiast")
                            .font(.subheadline)
                            .foregroundColor(.gray)

                        HStack(spacing: 25) {
                            VStack {
                                Text("12")
                                    .font(.title2.bold())
                                    .foregroundColor(.white)
                                Text("Posts")
                                    .foregroundColor(.gray)
                            }

                            VStack {
                                Text("48")
                                    .font(.title2.bold())
                                    .foregroundColor(.white)
                                Text("Friends")
                                    .foregroundColor(.gray)
                            }

                            VStack {
                                Text("5")
                                    .font(.title2.bold())
                                    .foregroundColor(.white)
                                Text("Games")
                                    .foregroundColor(.gray)
                            }
                        }
                        .padding(.top, 10)
                    }
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color.white.opacity(0.05))
                    .clipShape(RoundedRectangle(cornerRadius: 20))

                    // Screen-Time Guardian
                    VStack(alignment: .leading, spacing: 18) {

                        HStack {
                            Image(systemName: "clock.fill")
                                .foregroundColor(mintColor)

                            Text("Screen-Time Guardian")
                                .font(.headline)
                                .foregroundColor(.white)
                        }

                        Text("Manage your gaming time and build healthy habits.")
                            .font(.subheadline)
                            .foregroundColor(.gray)

                        HStack {
                            Text("Daily Screen-Time Limit")
                                .foregroundColor(.white)

                            Spacer()

                            Text("\(dailyLimit, specifier: "%.1f") hours")
                                .fontWeight(.bold)
                                .foregroundColor(mintColor)
                        }

                        Slider(
                            value: $dailyLimit,
                            in: 1...8,
                            step: 0.5
                        )
                        .tint(purpleColor)

                        Divider()
                            .overlay(Color.gray.opacity(0.3))

                        Toggle(isOn: $guardianEnabled) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Enable Guardian")
                                    .foregroundColor(.white)

                                Text("Receive reminders when you reach your limit.")
                                    .font(.caption)
                                    .foregroundColor(.gray)
                            }
                        }
                        .tint(mintColor)

                        HStack {
                            Image(systemName: "info.circle.fill")
                                .foregroundColor(mintColor)

                            Text("Take breaks and enjoy a balanced gaming experience!")
                                .font(.caption)
                                .foregroundColor(.gray)
                        }
                    }
                    .padding()
                    .background(Color.white.opacity(0.05))
                    .clipShape(RoundedRectangle(cornerRadius: 20))

                }
                .padding(20)
            }
        }
    }
}

#Preview {
    ProfileView()
        .preferredColorScheme(.dark)
}
